#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin"
cat > "$tmp/bin/dunstctl" <<'STUB'
#!/bin/sh
case "$1" in
  is-paused) [ -n "${DUNST_STATE:-}" ] || exit 1; printf '%s\n' "$DUNST_STATE" ;;
  set-paused) printf '%s\n' "$2" >> "$DUNST_ACTIONS" ;;
esac
STUB
cat > "$tmp/bin/notify-send" <<'STUB'
#!/bin/sh
printf 'notify\n' >> "$DUNST_ACTIONS"
STUB
cat > "$tmp/bin/eww" <<'STUB'
#!/bin/sh
exit 0
STUB
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:/usr/bin:/bin"
export DUNST_ACTIONS="$tmp/actions.log"

if "$ROOT/config/eww/System-Menu/scripts/dnd" --status >/dev/null 2>&1; then
  printf 'FAIL: unavailable Dunst state should fail safely.\n' >&2
  exit 1
fi
[[ ! -e "$DUNST_ACTIONS" ]] || {
  printf 'FAIL: DND attempted to change state while Dunst was unavailable.\n' >&2
  exit 1
}
printf 'PASS: unavailable Dunst state is handled without invalid test expressions or false toggles.\n'

export DUNST_STATE=false
[[ "$("$ROOT/config/eww/System-Menu/scripts/dnd" --status)" == Off ]] || exit 1
"$ROOT/config/eww/System-Menu/scripts/dnd" --toggle
grep -Fxq true "$DUNST_ACTIONS" || {
  printf 'FAIL: DND did not pause notifications from the unpaused state.\n' >&2
  exit 1
}
printf 'PASS: DND toggles notifications on from the unpaused state.\n'

: > "$DUNST_ACTIONS"
export DUNST_STATE=true
[[ "$("$ROOT/config/eww/System-Menu/scripts/dnd" --status)" == On ]] || exit 1
"$ROOT/config/eww/System-Menu/scripts/dnd" --toggle
grep -Fxq false "$DUNST_ACTIONS" && grep -Fxq notify "$DUNST_ACTIONS" || {
  printf 'FAIL: DND did not unpause and notify from the paused state.\n' >&2
  exit 1
}
printf 'PASS: DND toggles notifications off and sends its confirmation.\n'
