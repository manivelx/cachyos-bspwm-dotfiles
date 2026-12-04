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

expect_invalid_volume() {
  local label="$1" value="$2" status=0
  : > "$tmp/stdout"
  : > "$tmp/stderr"
  if "$script" --volume "$value" >"$tmp/stdout" 2>"$tmp/stderr"; then
    printf 'FAIL: %s was accepted.\n' "$label" >&2
    return 1
  else
    status=$?
  fi
  [[ "$status" -eq 2 ]] || {
    printf 'FAIL: %s returned status %s, expected 2.\n' "$label" "$status" >&2
    return 1
  }
  [[ ! -s "$tmp/stdout" ]] || {
    printf 'FAIL: %s unexpectedly wrote to stdout.\n' "$label" >&2
    return 1
  }
  printf '%s\n' 'Invalid volume value; expected a number from 0 to 100.' > "$tmp/expected-stderr"
  cmp -s "$tmp/expected-stderr" "$tmp/stderr" || {
    printf 'FAIL: %s produced incorrect stderr or newline formatting.\n' "$label" >&2
    diff -u "$tmp/expected-stderr" "$tmp/stderr" >&2 || true
    return 1
  }
  printf 'PASS: %s is rejected with exact error text and newline.\n' "$label"
}

expect_invalid_volume "malicious non-numeric input" "$payload"
[[ ! -e "$pwned" ]] || {
  printf 'FAIL: malicious volume input executed a command.\n' >&2
  exit 1
}
printf 'PASS: malicious volume input did not execute a command.\n'

expect_invalid_volume "out-of-range input" 101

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
