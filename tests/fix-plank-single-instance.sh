#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'touch "$tmp/stop"; wait "$watcher" 2>/dev/null || true; rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/runtime"

cat > "$tmp/bin/bspc" <<'STUB'
#!/bin/sh
[ "$1" = subscribe ] && [ "$2" = node_add ] || exit 2
printf 'started\n' >> "$WATCH_LOG"
while [ ! -e "$WATCH_STOP" ]; do sleep 0.05; done
STUB
cat > "$tmp/bin/xdo" <<'STUB'
#!/bin/sh
exit 0
STUB
chmod +x "$tmp/bin/bspc" "$tmp/bin/xdo"

export HOME="$tmp/home"
export XDG_RUNTIME_DIR="$tmp/runtime"
export DISPLAY=:88
export WATCH_LOG="$tmp/watch.log"
export WATCH_STOP="$tmp/stop"
mkdir -p "$HOME"
export PATH="$tmp/bin:/usr/bin:/bin"

bash "$ROOT/config/bspwm/scripts/fix-plank" &
watcher=$!
for _ in {1..50}; do
  [[ -s "$WATCH_LOG" ]] && break
  sleep 0.05
done
[[ -s "$WATCH_LOG" ]] || {
  printf 'FAIL: first Plank watcher did not start.\n' >&2
  exit 1
}

bash "$ROOT/config/bspwm/scripts/fix-plank"
count="$(wc -l < "$WATCH_LOG")"
[[ "$count" == 1 ]] || {
  printf 'FAIL: expected one watcher, got %s.\n' "$count" >&2
  exit 1
}
printf 'PASS: repeated BSPWM startup does not create duplicate Plank watchers.\n'

touch "$WATCH_STOP"
wait "$watcher"
watcher=""
