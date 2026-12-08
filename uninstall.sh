#!/bin/zsh
# LastLeaf 자동 실행을 해제하고 ~/Applications 의 앱을 지운다. (저장된 상태는 남겨 둔다)
LABEL=local.desktoppet.lastleaf
launchctl bootout "gui/$UID/$LABEL" 2>/dev/null || true
pkill -x LastLeaf 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -rf "$HOME/Applications/LastLeaf.app" "$HOME/Applications/마지막잎새.app"   # 예전 이름도
[[ -L "$HOME/.local/bin/leaf" ]] && rm -f "$HOME/.local/bin/leaf"
echo "자동 실행 해제 및 제거 완료"
