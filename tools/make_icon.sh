#!/bin/zsh
# 앱 아이콘 다시 만들기: zsh tools/make_icon.sh  →  assets/AppIcon.icns
# 잎새 그림이 바뀌었을 때만 돌리면 된다. main.swift 의 그리기 코드로 직접 그린다.
set -e
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
{ sed -n '/^let app = NSApplication.shared/q;p' main.swift; cat tools/icon_render.swift; } > "$TMP/icon.swift"
swiftc -O -swift-version 5 "$TMP/icon.swift" -o "$TMP/icon"
"$TMP/icon" "$TMP/AppIcon.iconset"
mkdir -p assets
iconutil -c icns "$TMP/AppIcon.iconset" -o assets/AppIcon.icns
echo "아이콘 완료: $(pwd)/assets/AppIcon.icns"
