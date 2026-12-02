#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
LOGGER="$ROOT/config/eww/Main/scripts/logger.zsh"

if ! command -v zsh >/dev/null 2>&1; then
  printf 'SKIP: zsh is not installed; logger injection tests were not run.\n'
  exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home"
export XDG_RUNTIME_DIR="$tmp/runtime"
mkdir -p -- "$HOME" "$XDG_RUNTIME_DIR" "$tmp/bin"
cat > "$tmp/bin/playerctl" <<'STUB'
#!/usr/bin/env sh
exit 0
STUB
chmod +x "$tmp/bin/playerctl"
export PATH="$tmp/bin:$PATH"
log="$HOME/.cache/dunst/notifications.txt"
pwned="$tmp/PWNED"

# Notification body must remain data, never become executable Python source.
DUNST_APP_NAME=Discord DUNST_URGENCY=NORMAL DUNST_ID=1 \
  DUNST_SUMMARY='safe summary' \
  DUNST_BODY="discord"$'\n'"line two"$'\n'"x'+__import__('os').system('touch $pwned')+'y" \
  zsh "$LOGGER"
test ! -e "$pwned"
printf 'PASS: notification body cannot execute injected Python.\n'

# Summary, app name and icon path must not be able to add a Yuck widget.
DUNST_APP_NAME='a"b' DUNST_URGENCY=NORMAL DUNST_ID=2 \
  DUNST_SUMMARY='x") (button :onclick "touch '"$pwned"'" "click' \
  DUNST_BODY='ordinary body' DUNST_ICON_PATH='x") (button :onclick "bad' \
  zsh "$LOGGER"
if grep -Fq '") (button :onclick' "$log"; then
  printf 'FAIL: notification data injected a Yuck button. Generated notification log follows:\n' >&2
  cat -- "$log" >&2
  printf '\n' >&2
  exit 1
fi
test ! -e "$pwned"
printf 'PASS: notification fields cannot inject Yuck buttons.\n'

# Non-numeric IDs are rejected before interpolation into commands or attributes.
before="$(wc -l < "$log")"
DUNST_APP_NAME=Discord DUNST_URGENCY=NORMAL DUNST_ID='1;touch' \
  DUNST_SUMMARY='ignored' DUNST_BODY='ignored' zsh "$LOGGER"
after="$(wc -l < "$log")"
test "$before" -eq "$after"
printf 'PASS: non-numeric Dunst IDs are rejected.\n'
