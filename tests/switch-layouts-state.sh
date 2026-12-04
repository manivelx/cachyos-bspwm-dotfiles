#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/home/.config/bspwm/scripts" "$tmp/bin"
state="$tmp/home/.config/bspwm/scripts/current-layout"
log="$tmp/layout.log"

cat > "$tmp/bin/bsp-layout" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$LAYOUT_LOG"
[[ "${BSP_LAYOUT_FAIL:-0}" != 1 ]]
STUB
chmod +x "$tmp/bin/bsp-layout"
export HOME="$tmp/home" PATH="$tmp/bin:$PATH" LAYOUT_LOG="$log"
script="$ROOT/config/bspwm/scripts/switch-layouts"

printf '[~]\n' > "$state"
: > "$log"
"$script"
[[ "$(<"$state")" == '[=]' && "$(<"$log")" == 'set tiled' ]]
printf 'PASS: successful layout change advances the indicator.\n'

printf '[=]\n' > "$state"
: > "$log"
if BSP_LAYOUT_FAIL=1 "$script" >/dev/null 2>&1; then
  printf 'FAIL: failed bsp-layout command returned success.\n' >&2
  exit 1
fi
[[ "$(<"$state")" == '[=]' ]]
printf 'PASS: failed layout change leaves the indicator unchanged.\n'

printf '[unknown]\n' > "$state"
if PATH="$tmp/empty" "$script" >/dev/null 2>&1; then
  printf 'FAIL: invalid layout marker was accepted.\n' >&2
  exit 1
fi
printf 'PASS: invalid layout markers are rejected.\n'

rm -f "$tmp/bin/bsp-layout"
printf '[~]\n' > "$state"
if "$script" >/dev/null 2>&1; then
  printf 'FAIL: missing bsp-layout dependency was accepted.\n' >&2
  exit 1
else
  status=$?
  [[ "$status" == 127 ]]
fi
[[ "$(<"$state")" == '[~]' ]]
printf 'PASS: missing bsp-layout fails without changing the indicator.\n'
