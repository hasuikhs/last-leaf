#!/bin/zsh
# 배포용 DMG 만들기: zsh package.sh  →  build/LastLeaf-<버전>.dmg
# Apple 실리콘·Intel 둘 다 도는 앱을 담는다. 받는 사람은 앱을 응용 프로그램 폴더로 끌어다 놓으면 된다.
set -e
cd "$(dirname "$0")"

UNIVERSAL=1 zsh ./build.sh
APP="build/LastLeaf.app"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")
DMG="build/LastLeaf-$VERSION.dmg"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/처음 열 때 읽어 주세요.txt" <<'TXT'
🌿 LastLeaf 설치

1. LastLeaf 아이콘을 옆의 Applications(응용 프로그램) 폴더로 끌어다 놓아요.
2. 응용 프로그램 폴더에서 LastLeaf를 열어요.

"확인되지 않은 개발자" 또는 "열 수 없습니다" 창이 뜨면
  → 완료(또는 취소)를 누르고
  → 시스템 설정 › 개인정보 보호 및 보안 맨 아래의 "그래도 열기"를 눌러요.
  (Apple 공증을 받지 않은 앱이라 처음 한 번만 그래요.)

"그래도 열기"가 안 보이거나 "손상되었기 때문에 열 수 없습니다"가 뜨면
  → 터미널에 아래 줄을 붙여 넣고 다시 열어요.
     xattr -dr com.apple.quarantine /Applications/LastLeaf.app
  → 또는 터미널에 아래 한 줄로 설치해도 돼요 (이 창 없이 바로 설치돼요).
     curl -fsSL https://raw.githubusercontent.com/hasuikhs/last-leaf/main/get.sh | zsh

켜지면 화면 아래에 화분이 나타나고, 메뉴 막대에 🌿 가 생겨요.
Mac을 켤 때마다 같이 켜지고, 🌿 › ⚙️ 설정 › 로그인할 때 켜기 에서 끌 수 있어요.
TXT

rm -f "$DMG"
hdiutil create -volname "LastLeaf" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null 2>&1
echo "패키지 완료: $(pwd)/$DMG ($(du -h "$DMG" | cut -f1 | xargs))"
