#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin"
log="$tmp/power.log"

cat > "$tmp/bin/bluetoothctl" <<'STUB'
#!/usr/bin/env bash
case "${1:-}" in
  show)
    [[ "${BT_SHOW_FAIL:-0}" == 1 ]] && exit 1
    case "${BT_STATE:-no}" in
      yes|no) printf 'Controller AA:BB:CC:DD:EE:FF\n\tPowered: %s\n' "$BT_STATE" ;;
      missing) printf 'Controller AA:BB:CC:DD:EE:FF\n' ;;
      invalid) printf 'Powered: maybe\n' ;;
    esac
    ;;
  power) printf '%s\n' "$2" >> "$BT_LOG" ;;
  *) exit 2 ;;
esac
STUB
chmod +x "$tmp/bin/bluetoothctl"
export PATH="$tmp/bin:$PATH" BT_LOG="$log"
script="$ROOT/config/polybar/scripts/toggle-bluetooth"

: > "$log"
BT_STATE=no "$script" >/dev/null
[[ "$(cat "$log")" == on ]]
printf 'PASS: Bluetooth off state toggles power on.\n'

: > "$log"
BT_STATE=yes "$script" >/dev/null
[[ "$(cat "$log")" == off ]]
printf 'PASS: Bluetooth on state toggles power off.\n'

for state in missing invalid; do
  : > "$log"
  if BT_STATE="$state" "$script" >/dev/null 2>&1; then
    printf 'FAIL: %s state was accepted.\n' "$state" >&2
    exit 1
  fi
  [[ ! -s "$log" ]]
done
printf 'PASS: missing and invalid Bluetooth states fail without issuing a power command.\n'

: > "$log"
if BT_SHOW_FAIL=1 "$script" >/dev/null 2>&1; then
  printf 'FAIL: failed Bluetooth status query was accepted.\n' >&2
  exit 1
fi
[[ ! -s "$log" ]]
printf 'PASS: Bluetooth status-query failures fail closed.\n'

if PATH="$tmp/empty" /bin/sh "$script" >/dev/null 2>&1; then
  printf 'FAIL: missing bluetoothctl was accepted.\n' >&2
  exit 1
else
  status=$?
  [[ "$status" == 127 ]]
fi
printf 'PASS: missing bluetoothctl reports a clear dependency failure.\n'
