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
  DUNST_BODY='body") (button :onclick "body-injected' DUNST_ICON_PATH='x") (button :onclick "bad' \
  zsh "$LOGGER"

# Parse Yuck string boundaries before looking for executable attributes. An
# escaped quote (\\") is data; only :onclick outside a quoted string is code.
if ! awk '
{
  in_string = 0
  escaped = 0
  opens = 0
  closes = 0
  for (i = 1; i <= length($0); i++) {
    ch = substr($0, i, 1)
    if (in_string) {
      if (escaped) {
        escaped = 0
        continue
      }
      if (ch == "\\") {
        escaped = 1
        continue
      }
      if (ch == "\"") in_string = 0
    } else {
      if (ch == "\"") {
        in_string = 1
        continue
      }
      if (substr($0, i, 8) == ":onclick") injected = 1
      if (ch == "(") {
        opens++
        if (i != 1) injected = 1
      }
      if (ch == ")") {
        closes++
        if (i != length($0)) injected = 1
      }
    }
  }
  if (in_string || escaped || opens != 1 || closes != 1) malformed = 1
}
END {
  if (injected || malformed) exit 1
  exit 0
}
' "$log"; then
  printf 'FAIL: notification data escaped its Yuck string or injected an executable attribute. Generated notification log follows:\n' >&2
  cat -- "$log" >&2
  printf '\n' >&2
  exit 1
fi
test ! -e "$pwned"
printf 'PASS: notification fields remain inside Yuck strings; no executable button attribute was injected.\n'

# Non-numeric IDs are rejected before interpolation into commands or attributes.
before="$(wc -l < "$log")"
DUNST_APP_NAME=Discord DUNST_URGENCY=NORMAL DUNST_ID='1;touch' \
  DUNST_SUMMARY='ignored' DUNST_BODY='ignored' zsh "$LOGGER"
after="$(wc -l < "$log")"
test "$before" -eq "$after"
printf 'PASS: non-numeric Dunst IDs are rejected.\n'
