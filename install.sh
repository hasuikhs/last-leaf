#!/bin/zsh
# LastLeaf 를 ~/Applications 에 설치하고 로그인 시 자동 실행되도록 LaunchAgent 를 등록한다.
set -e
cd "$(dirname "$0")"

LABEL=local.desktoppet.lastleaf
DEST="$HOME/Applications/LastLeaf.app"
OLD_DEST="$HOME/Applications/마지막잎새.app"   # 예전 이름
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

zsh ./build.sh   # ZIP 으로 받아 실행 권한이 빠져 있어도 되게

# 예전 이름(Mongle)으로 설치된 것이 있으면 저장된 상태를 옮기고 정리한다
OLD_LABEL=local.desktoppet.mongle
if [[ -f "$HOME/Library/LaunchAgents/$OLD_LABEL.plist" || -d "$HOME/Applications/Mongle.app" ]]; then
  launchctl bootout "gui/$UID/$OLD_LABEL" 2>/dev/null || true
  pkill -x Mongle 2>/dev/null || true
  sleep 1   # 종료 시 마지막 상태 저장을 기다린다
  if defaults read "$OLD_LABEL" >/dev/null 2>&1 && ! defaults read "$LABEL" >/dev/null 2>&1; then
    defaults export "$OLD_LABEL" - | sed 's/<key>mongle\./<key>leaf./' | defaults import "$LABEL" -
  fi
  rm -f "$HOME/Library/LaunchAgents/$OLD_LABEL.plist"
  rm -rf "$HOME/Applications/Mongle.app"
  echo "예전 Mongle 설치를 정리하고 상태를 옮겼어요"
fi

# 실행 중인 LastLeaf 정리
launchctl bootout "gui/$UID/$LABEL" 2>/dev/null || true
pkill -x LastLeaf 2>/dev/null || true

mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$DEST" "$OLD_DEST"
cp -R "build/LastLeaf.app" "$DEST"

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>$DEST/Contents/MacOS/LastLeaf</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><false/>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
PLIST

launchctl bootstrap "gui/$UID" "$PLIST"

# 터미널에서 `leaf say "…"` 로 부를 수 있게 한다
mkdir -p "$HOME/.local/bin"
ln -sf "$DEST/Contents/MacOS/LastLeaf" "$HOME/.local/bin/leaf"
echo "터미널 명령: ~/.local/bin/leaf (leaf help)"
if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
  echo "leaf 를 바로 쓰려면 아래 줄을 한 번 실행하고 터미널을 새로 열어요:"
  echo "  echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.zshrc"
fi
echo "설치 완료: $DEST (로그인 시 자동 실행)"
