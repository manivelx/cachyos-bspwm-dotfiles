#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p -- "$tmp/bin"

cat > "$tmp/bin/bluetoothctl" <<'STUB'
#!/usr/bin/env bash
case "${1:-}" in
  show)
    if [[ "${BT_POWERED:-0}" == 1 ]]; then
      printf 'Powered: yes\\n'
    else
      printf 'Powered: no\\n'
    fi
    ;;
  devices)
    if [[ "${BT_CONNECTED:-0}" == 1 ]]; then
      printf 'Device 00:11:22:33:44:55 Test headset\\n'
    fi
    ;;
esac
STUB
chmod +x "$tmp/bin/bluetoothctl"
export PATH="$tmp/bin:$PATH"

script="$ROOT/config/polybar/scripts/bluetooth"
[[ -z "$(BT_POWERED=0 "$script")" ]] || {
  printf 'FAIL: Bluetooth-off state displayed an icon.\\n' >&2
  exit 1
}
printf 'PASS: powered-off Bluetooth has no icon.\\n'

powered="$(BT_POWERED=1 BT_CONNECTED=0 "$script")"
[[ "$powered" == "󰂯" ]] || {
  printf 'FAIL: powered but disconnected Bluetooth returned %s.\\n' "$powered" >&2
  exit 1
}
printf 'PASS: powered and disconnected Bluetooth uses the idle icon.\\n'

connected="$(BT_POWERED=1 BT_CONNECTED=1 "$script")"
[[ "$connected" == "󰂱" ]] || {
  printf 'FAIL: connected Bluetooth returned %s.\\n' "$connected" >&2
  exit 1
}
printf 'PASS: connected Bluetooth uses the connected icon.\\n'
