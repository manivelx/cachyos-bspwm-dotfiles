#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home"
mkdir -p -- "$HOME/.lyrics" "$tmp/bin"
cp -- "$ROOT/config/eww/Player/scripts/music-line.py" "$tmp/music-line.py"

cat > "$tmp/bin/playerctl" <<'STUB'
#!/usr/bin/env bash
case "${1:-} ${2:-}" in
  "metadata title") printf 'Test Song\n' ;;
  "metadata artist") printf 'Test Artist\n' ;;
  "position -p") printf '%s\n' "${PLAYER_POSITION:-5.0}" ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$tmp/bin/playerctl"
export PATH="$tmp/bin:$PATH"

cat > "$HOME/.lyrics/Test Artist - Test Song.lrc" <<'LRC'
[ti:Test Song]
[ar:Test Artist]
[00:05.00]Hello from the first timestamp
[00:10.50]Second lyric line
LRC

python3 "$tmp/music-line.py"
cache="$HOME/.cache/line.txt"
[[ -f "$cache" ]] || {
  printf 'FAIL: lyric cache file was not created.\n' >&2
  exit 1
}
[[ "$(<"$cache")" == "Hello from the first timestamp" ]] || {
  printf 'FAIL: first lyric was parsed incorrectly: %s\n' "$(<"$cache")" >&2
  exit 1
}
printf 'PASS: lyric cache is created and LRC text is parsed without timestamp residue.\n'

export PLAYER_POSITION=10.7
python3 "$tmp/music-line.py"
[[ "$(<"$cache")" == "Second lyric line" ]] || {
  printf 'FAIL: lyric line did not advance at the next timestamp: %s\n' "$(<"$cache")" >&2
  exit 1
}
printf 'PASS: lyric cache advances to the matching timestamp.\n'
