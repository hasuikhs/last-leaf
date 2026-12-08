#!/bin/zsh
# LastLeaf 빌드: ./build.sh  →  build/LastLeaf.app
#   UNIVERSAL=1 ./build.sh  : Apple 실리콘·Intel 둘 다 도는 앱 (배포용, package.sh 가 쓴다)
set -e
cd "$(dirname "$0")"

VERSION="1.1"
APP="build/LastLeaf.app"
rm -rf "$APP" "build/마지막잎새.app"   # 예전 이름으로 빌드한 것도 치운다
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

if [[ "$UNIVERSAL" == 1 ]]; then
  for arch in arm64 x86_64; do
    swiftc -O -swift-version 5 -target $arch-apple-macos13 main.swift -o "build/LastLeaf-$arch"
  done
  lipo -create build/LastLeaf-arm64 build/LastLeaf-x86_64 -output "$APP/Contents/MacOS/LastLeaf"
  rm -f build/LastLeaf-arm64 build/LastLeaf-x86_64
else
  swiftc -O -swift-version 5 main.swift -o "$APP/Contents/MacOS/LastLeaf"
fi
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>LastLeaf</string>
  <key>CFBundleDisplayName</key><string>LastLeaf</string>
  <key>CFBundleIdentifier</key><string>local.desktoppet.lastleaf</string>
  <key>CFBundleExecutable</key><string>LastLeaf</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSCalendarsFullAccessUsageDescription</key><string>회의 전에 잎새가 알려 주려면 캘린더 일정을 읽어야 해요.</string>
  <key>NSCalendarsUsageDescription</key><string>회의 전에 잎새가 알려 주려면 캘린더 일정을 읽어야 해요.</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "빌드 완료: $(pwd)/$APP"
