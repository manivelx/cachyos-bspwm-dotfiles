#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/runtime" "$tmp/attacker"
chmod 700 "$tmp/attacker"

cat > "$tmp/bin/setsid" <<'STUB'
#!/bin/sh
printf 'setsid invoked\n' >> "$ACTION_LOG"
exit 0
STUB
cat > "$tmp/bin/sxhkd" <<'STUB'
#!/bin/sh
printf 'sxhkd invoked\n' >> "$ACTION_LOG"
exit 0
STUB
cat > "$tmp/bin/pgrep" <<'STUB'
#!/bin/sh
exit 1
STUB
cat > "$tmp/bin/sleep" <<'STUB'
#!/bin/sh
exit 0
STUB
chmod +x "$tmp/bin/"*
export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/runtime" USER=lock-test
export ACTION_LOG="$tmp/actions.log"
export PATH="$tmp/bin:/usr/bin:/bin"

# Simulate a directory planted at the predictable runtime path.
printf 'marker x\n' > "$tmp/attacker/state"
printf '/bin/true\n' > "$tmp/attacker/sxhkd.args"
printf 'LD_PRELOAD=/tmp/attacker.so\n' > "$tmp/attacker/sxhkd.env"
ln -s "$tmp/attacker" "$XDG_RUNTIME_DIR/mr-lock"

if bash "$ROOT/home/.scripts/lock-orbital" >"$tmp/lock.out" 2>&1; then
  printf 'FAIL: lock-orbital accepted a symlinked runtime directory.\n' >&2
  exit 1
fi
bash "$ROOT/home/.local/bin/mr-lock-restore"

[[ ! -e "$ACTION_LOG" ]] || {
  printf 'FAIL: lock restoration launched a process from an unsafe runtime directory.\n' >&2
  exit 1
}
[[ -f "$tmp/attacker/state" ]] || {
  printf 'FAIL: unsafe external state was modified.\n' >&2
  exit 1
}
printf 'PASS: lock and restore reject a symlinked runtime directory without consuming its state.\n'
