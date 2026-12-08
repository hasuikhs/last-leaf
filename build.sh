#!/bin/zsh
# 마지막잎새 빌드: ./build.sh  →  build/마지막잎새.app
set -e
cd "$(dirname "$0")"

APP="build/마지막잎새.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc -O -swift-version 5 main.swift -o "$APP/Contents/MacOS/LastLeaf"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>마지막잎새</string>
  <key>CFBundleDisplayName</key><string>마지막잎새</string>
  <key>CFBundleIdentifier</key><string>local.desktoppet.lastleaf</string>
  <key>CFBundleExecutable</key><string>LastLeaf</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSCalendarsFullAccessUsageDescription</key><string>회의 5분 전에 잎새가 알려 주려면 캘린더 일정을 읽어야 해요.</string>
  <key>NSCalendarsUsageDescription</key><string>회의 5분 전에 잎새가 알려 주려면 캘린더 일정을 읽어야 해요.</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "빌드 완료: $(pwd)/$APP"
