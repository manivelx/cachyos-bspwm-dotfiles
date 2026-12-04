#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home/.config/eww" "$tmp/runtime/mr-clickaway"

cat > "$tmp/bin/eww" <<'STUB'
#!/bin/sh
exit 0
STUB
cat > "$tmp/bin/xprop" <<'STUB'
#!/bin/sh
exit 0
STUB
cat > "$tmp/bin/xdotool" <<'STUB'
#!/bin/sh
case "$1" in
  getwindowgeometry)
    cat <<OUT
WINDOW=123
X=10
Y=10
WIDTH=200
HEIGHT=100
touch "$INJECTION_MARKER"
OUT
    ;;
  *) exit 0 ;;
esac
STUB
cat > "$tmp/bin/bspc" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "$BSPC_LOG"
STUB
chmod +x "$tmp/bin/"*

export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/runtime"
export PATH="$tmp/bin:/usr/bin:/bin"
export INJECTION_MARKER="$tmp/injected"
export BSPC_LOG="$tmp/bspc.log"
printf '123 0 0\n' > "$XDG_RUNTIME_DIR/mr-clickaway/float.list"

MR_BAR_H=0 bash "$ROOT/config/bspwm/scripts/mr-clickaway" --click 100 80

[[ ! -e "$INJECTION_MARKER" ]] || {
  printf 'FAIL: geometry output was evaluated as shell code.\n' >&2
  exit 1
}
[[ ! -e "$BSPC_LOG" ]] || {
  printf 'FAIL: a click inside a valid window geometry was treated as outside.\n' >&2
  exit 1
}
printf 'PASS: clickaway parses window geometry as data and rejects injected shell commands.\n'
