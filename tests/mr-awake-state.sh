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
printf '%s\n' "$*" >> "$PKILL_LOG"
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
export PKILL_LOG="$tmp/pkill.log"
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
# Verify pkill is constrained to the current UID and intended inhibitor tag.
expected_pkill="-u $(id -u) -f systemd-inhibit --what=idle:sleep --who=mr-awake"
grep -Fxq -- "$expected_pkill" "$PKILL_LOG" || {
  printf 'FAIL: inhibitor cleanup was not restricted to current UID and exact tag.\n' >&2
  cat "$PKILL_LOG" >&2
  exit 1
}
printf 'PASS: inhibitor cleanup is restricted to the current UID and exact tag.\n'

# Accept a real, owned legacy directory and regular state file.
legacy_user="mr-awake-legacy-${BASHPID}"
legacy_dir="/tmp/mr-awake-$legacy_user"
mkdir -p -- "$legacy_dir"
printf 'TO=420\nCY=90\nDP=300 600 900\nEN=1\n' > "$legacy_dir/state"
chmod 700 "$legacy_dir"
chmod 600 "$legacy_dir/state"
[[ -O "$legacy_dir" && -O "$legacy_dir/state" ]] || {
  printf 'FAIL: legacy fixture is not owned by current user.\n' >&2
  exit 1
}
legacy_status="$(env -u XDG_RUNTIME_DIR USER="$legacy_user" HOME="$tmp/home" PATH="$PATH" "$SCRIPT" status)"
[[ "$legacy_status" == on ]] || {
  printf 'FAIL: owned legacy state was not recognized.\n' >&2
  exit 1
}
env -u XDG_RUNTIME_DIR USER="$legacy_user" HOME="$tmp/home" PATH="$PATH" "$SCRIPT" off
[[ ! -e "$legacy_dir/state" ]] || {
  printf 'FAIL: accepted legacy state was not cleared.\n' >&2
  exit 1
}
grep -Fxq 's 420 90' "$XSET_LOG" && grep -Fxq 'dpms 300 600 900' "$XSET_LOG" || {
  printf 'FAIL: legacy state values were not restored.\n' >&2
  exit 1
}
rm -rf -- "$legacy_dir"
printf 'PASS: owned legacy /tmp state is recognized, restored, and cleared.\n'

# Reject a symlinked legacy directory.
legacy_user="mr-awake-linkdir-${BASHPID}"
legacy_dir="/tmp/mr-awake-$legacy_user"
mkdir -p -- "$tmp/legacy-dir-target"
printf 'TO=123\nCY=45\nDP=1 2 3\nEN=1\n' > "$tmp/legacy-dir-target/state"
ln -s -- "$tmp/legacy-dir-target" "$legacy_dir"
legacy_status="$(env -u XDG_RUNTIME_DIR USER="$legacy_user" HOME="$tmp/home" PATH="$PATH" "$SCRIPT" status)"
[[ "$legacy_status" == off && -f "$tmp/legacy-dir-target/state" ]] || {
  printf 'FAIL: symlinked legacy directory was followed.\n' >&2
  exit 1
}
rm -f -- "$legacy_dir"
printf 'PASS: symlinked legacy directory is rejected.\n'

# Reject a symlinked legacy state file.
legacy_user="mr-awake-linkfile-${BASHPID}"
legacy_dir="/tmp/mr-awake-$legacy_user"
mkdir -p -- "$legacy_dir"
printf 'TO=123\nCY=45\nDP=1 2 3\nEN=1\n' > "$tmp/legacy-state-target"
ln -s -- "$tmp/legacy-state-target" "$legacy_dir/state"
legacy_status="$(env -u XDG_RUNTIME_DIR USER="$legacy_user" HOME="$tmp/home" PATH="$PATH" "$SCRIPT" status)"
[[ "$legacy_status" == off && -f "$tmp/legacy-state-target" ]] || {
  printf 'FAIL: symlinked legacy state file was followed.\n' >&2
  exit 1
}
rm -rf -- "$legacy_dir"
printf 'PASS: symlinked legacy state file is rejected.\n'
