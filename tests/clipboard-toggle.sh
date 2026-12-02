#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home"
export XDG_RUNTIME_DIR="$tmp/runtime"
mkdir -p -- "$HOME/.config/rofi" "$XDG_RUNTIME_DIR" "$tmp/bin"
cp -- "$ROOT/config/rofi/clipboard.sh" "$HOME/.config/rofi/clipboard.sh"
: > "$HOME/.config/rofi/mr-clipd"

cat > "$tmp/bin/python3" <<'STUB'
#!/usr/bin/env bash
case "${2:-}" in
  count) printf '1\n' ;;
  list) printf 'clipboard entry\n' ;;
  pick) exit 0 ;;
  *) exit 0 ;;
esac
STUB
cat > "$tmp/bin/pgrep" <<'STUB'
#!/usr/bin/env sh
exit 0
STUB
cat > "$tmp/bin/ps" <<'STUB'
#!/usr/bin/env sh
printf 'rofi\n'
STUB
cat > "$tmp/bin/rofi" <<'STUB'
#!/usr/bin/env sh
exec sleep 30
STUB
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"

pidfile="$XDG_RUNTIME_DIR/mr-clipboard-rofi.pid"
"$HOME/.config/rofi/clipboard.sh" &
launcher_pid=$!

for _ in {1..50}; do
  [[ -s "$pidfile" ]] && break
  sleep 0.1
done

if [[ ! -s "$pidfile" ]]; then
  printf 'FAIL: clipboard launcher did not create its Rofi PID file.\n' >&2
  exit 1
fi

rofi_pid="$(<"$pidfile")"
[[ "$rofi_pid" =~ ^[0-9]+$ ]] || {
  printf 'FAIL: PID file does not contain a numeric process ID.\n' >&2
  exit 1
}
mode="$(stat -c '%a' "$pidfile")"
[[ "$mode" == 600 ]] || {
  printf 'FAIL: PID file permissions are %s, expected 600.\n' "$mode" >&2
  exit 1
}

"$HOME/.config/rofi/clipboard.sh"
[[ ! -e "$pidfile" ]] || {
  printf 'FAIL: second invocation did not remove the active PID file.\n' >&2
  exit 1
}

for _ in {1..50}; do
  kill -0 "$launcher_pid" 2>/dev/null || break
  sleep 0.1
done
if kill -0 "$rofi_pid" 2>/dev/null; then
  printf 'FAIL: second invocation did not terminate the first Rofi process.\n' >&2
  exit 1
fi
wait "$launcher_pid" 2>/dev/null || true
printf 'PASS: clipboard Rofi PID is recorded securely and a second invocation closes it.\n'
