#!/bin/zsh
# LastLeaf 한 줄 설치 (개발 도구 필요 없음):
#   curl -fsSL https://raw.githubusercontent.com/hasuikhs/last-leaf/main/get.sh | zsh
# 최신 릴리스 DMG 를 받아 응용 프로그램 폴더에 넣고 켠다.
# 터미널로 받은 파일에는 '인터넷에서 받음' 표시가 붙지 않아 "확인되지 않은 개발자" 창 없이 열린다.
#   DEST_DIR=…  설치할 폴더 (기본: /Applications, 쓸 수 없으면 ~/Applications)
#   NO_OPEN=1   설치만 하고 켜지 않기
set -e

REPO="hasuikhs/last-leaf"
APP_NAME="LastLeaf.app"
OLD_APP_NAME="마지막잎새.app"   # 예전 이름: 그 이름으로 묶인 릴리스도 받고, 깔려 있던 예전 앱은 치운다

say() { print -r -- "🌿 $1" }
fail() { print -r -- "❌ $1" >&2; exit 1 }

# macOS 13 이상
major=$(sw_vers -productVersion | cut -d. -f1)
(( major >= 13 )) || fail "macOS 13 Ventura 이상에서만 돌아가요 (지금: $(sw_vers -productVersion))"

say "최신 버전을 찾는 중…"
json=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest") || fail "릴리스 정보를 못 받았어요. 인터넷 연결을 확인해 주세요."
url=$(print -r -- "$json" | grep -o '"browser_download_url": *"[^"]*\.dmg"' | head -1 | sed 's/.*"\(https[^"]*\)"/\1/')
tag=$(print -r -- "$json" | grep -o '"tag_name": *"[^"]*"' | head -1 | sed 's/.*"\([^"]*\)"$/\1/')
[[ -n "$url" ]] || fail "릴리스에서 DMG 파일을 못 찾았어요."

TMP=$(mktemp -d)
MNT="$TMP/mnt"
cleanup() { hdiutil detach "$MNT" -quiet >/dev/null 2>&1 || true; rm -rf "$TMP" }
trap cleanup EXIT

say "$tag 내려받는 중…"
curl -fL --progress-bar -o "$TMP/LastLeaf.dmg" "$url" || fail "내려받기에 실패했어요."
mkdir -p "$MNT"
hdiutil attach -nobrowse -readonly -mountpoint "$MNT" "$TMP/LastLeaf.dmg" >/dev/null 2>&1 || fail "DMG 를 열지 못했어요."
SRC="$MNT/$APP_NAME"
[[ -d "$SRC" ]] || SRC="$MNT/$OLD_APP_NAME"
[[ -d "$SRC" ]] || fail "DMG 안에 앱이 없어요."

if [[ -z "$DEST_DIR" ]]; then
  if [[ -w /Applications ]]; then DEST_DIR=/Applications; else DEST_DIR="$HOME/Applications"; fi
fi
mkdir -p "$DEST_DIR"
DEST="$DEST_DIR/$APP_NAME"

# 켜져 있으면 끄고 (마지막 상태를 저장할 시간을 준다) 바꿔 넣는다. 키우던 기록은 그대로 남는다
if pgrep -x LastLeaf >/dev/null 2>&1 && [[ -z "$NO_OPEN" ]]; then
  say "켜져 있던 잎새를 잠깐 끌게요…"
  pkill -x LastLeaf || true
  sleep 1
fi
rm -rf "$DEST" "$DEST_DIR/$OLD_APP_NAME"
ditto "$SRC" "$DEST"
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true   # 브라우저로 받은 예전 설치본에 붙은 표시도 지운다

say "설치 완료: $DEST"
if [[ -z "$NO_OPEN" ]]; then
  open "$DEST"
  say "화면 아래에 잎새가 나타나고, 메뉴바에 🌿 가 생겨요. 터미널은 닫아도 돼요."
fi
