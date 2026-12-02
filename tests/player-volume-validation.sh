#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home"
export PLAYERCTL_LOG="$tmp/playerctl.log"
mkdir -p -- "$HOME/.config/eww/Player/scripts" "$tmp/bin"
cp -- "$ROOT/config/eww/Player/scripts/player" "$HOME/.config/eww/Player/scripts/player"

cat > "$tmp/bin/playerctl" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == volume && $# -eq 1 ]]; then
  printf '0.75\n'
else
  printf '%s\n' "$*" >> "$PLAYERCTL_LOG"
fi
STUB
chmod +x "$tmp/bin/playerctl"
export PATH="$tmp/bin:$PATH"

script="$HOME/.config/eww/Player/scripts/player"
pwned="$tmp/PWNED"
payload="0) or __import__('os').system('touch $pwned') or (0"

if "$script" --volume "$payload" 2>/dev/null; then
  printf 'FAIL: malicious volume input was accepted.\n' >&2
  exit 1
else
  status=$?
  [[ "$status" -eq 2 ]] || {
    printf 'FAIL: malicious input returned status %s, expected 2.\n' "$status" >&2
    exit 1
  }
fi
[[ ! -e "$pwned" ]] || {
  printf 'FAIL: malicious volume input executed a command.\n' >&2
  exit 1
}
printf 'PASS: non-numeric volume input is rejected without execution.\n'

if "$script" --volume 101 2>/dev/null; then
  printf 'FAIL: out-of-range volume input was accepted.\n' >&2
  exit 1
fi
printf 'PASS: out-of-range volume input is rejected.\n'

: > "$PLAYERCTL_LOG"
"$script" --volume 50.5
grep -Fxq 'volume 0.505000' "$PLAYERCTL_LOG"
printf 'PASS: valid volume input is converted and passed as a single argument.\n'

current="$("$script" --current-volume)"
[[ "$current" == 75 ]] || {
  printf 'FAIL: current volume conversion returned %s, expected 75.\n' "$current" >&2
  exit 1
}
printf 'PASS: current volume is converted to a percentage.\n'
