#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/runtime"

cat > "$tmp/bin/xset" <<'STUB'
#!/bin/sh
if [ "$1" = q ]; then
  cat <<'OUT'
Screen Saver:
  timeout: 420    cycle: 90
DPMS (Energy Star):
  Standby: 300    Suspend: 600    Off: 900
DPMS is Enabled
OUT
else
  printf '%s\n' "$*" >> "$XSET_LOG"
fi
STUB
cat > "$tmp/bin/systemd-inhibit" <<'STUB'
#!/bin/sh
exit 0
STUB
cat > "$tmp/bin/setsid" <<'STUB'
#!/bin/sh
"$@"
STUB
cat > "$tmp/bin/pkill" <<'STUB'
#!/bin/sh
exit 0
STUB
cat > "$tmp/bin/notify-send" <<'STUB'
#!/bin/sh
exit 0
STUB
cat > "$tmp/bin/xfconf-query" <<'STUB'
#!/bin/sh
exit 0
STUB
chmod +x "$tmp/bin/"*

export HOME="$tmp/home"
export XDG_RUNTIME_DIR="$tmp/runtime"
export USER=mr-awake-test
export XSET_LOG="$tmp/xset.log"
export PATH="$tmp/bin:/usr/bin:/bin"
SCRIPT="$ROOT/home/.local/bin/mr-awake"
STATE="$XDG_RUNTIME_DIR/mr-awake-$USER/state"
DIR="$(dirname "$STATE")"

"$SCRIPT" on
[[ -f "$STATE" && ! -L "$STATE" ]] || {
  printf 'FAIL: keep-awake state was not created as a regular file.\n' >&2
  exit 1
}
[[ "$(stat -c '%a' "$STATE")" == 600 && "$(stat -c '%a' "$DIR")" == 700 ]] || {
  printf 'FAIL: keep-awake state permissions are not private.\n' >&2
  exit 1
}
[[ "$("$SCRIPT" status)" == on ]] || {
  printf 'FAIL: keep-awake status did not report on.\n' >&2
  exit 1
}
printf 'PASS: keep-awake state is stored with private directory and file permissions.\n'

# A modified state file must be treated as data, never executed as shell.
printf 'TO=420\nCY=90\nDP=300 600 900\nEN=1\nEXEC=$(touch "%s/pwned")\n' "$tmp" > "$STATE"
"$SCRIPT" off
[[ ! -e "$tmp/pwned" ]] || {
  printf 'FAIL: keep-awake state content was executed.\n' >&2
  exit 1
}
[[ ! -e "$STATE" ]] || {
  printf 'FAIL: keep-awake state was not cleared after turning off.\n' >&2
  exit 1
}
grep -Fxq 's 420 90' "$XSET_LOG" && grep -Fxq 'dpms 300 600 900' "$XSET_LOG" || {
  printf 'FAIL: validated state values were not restored.\n' >&2
  exit 1
}
printf 'PASS: keep-awake state is parsed safely and timer values are restored.\n'

