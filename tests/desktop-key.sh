#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin"
log="$tmp/bspc.log"

cat > "$tmp/bin/bspc" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$BSPC_LOG"
case "$1 $2" in
  'query -D') printf '%s\n' "${BSPC_DESKTOPS:-1}" ;;
esac
STUB
chmod +x "$tmp/bin/bspc"
export PATH="$tmp/bin:$PATH" BSPC_LOG="$log"
script="$ROOT/config/bspwm/scripts/desktop-key"

: > "$log"
if "$script" invalid 2; then
  printf 'FAIL: invalid action was accepted.\n' >&2
  exit 1
fi
[[ ! -s "$log" ]]
printf 'PASS: invalid actions are rejected before querying or creating desktops.\n'

: > "$log"
BSPC_DESKTOPS=1 "$script" focus 1
[[ "$(tail -n 1 "$log")" == 'desktop -f 1' ]]
printf 'PASS: existing desktop can be focused without creating another.\n'

: > "$log"
BSPC_DESKTOPS=1 "$script" move 2
grep -Fxq 'monitor -a 2' "$log"
grep -Fxq 'node -d 2 --follow' "$log"
printf 'PASS: missing desktop is created before moving the focused node.\n'
