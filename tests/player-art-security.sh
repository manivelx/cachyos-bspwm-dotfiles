#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/home/.config/eww" "$tmp/bin"
cat > "$tmp/home/.config/eww/media-ctl" <<'STUB'
#!/bin/sh
[ "$1" = pick ] && printf '%s\n' spotify
STUB
cat > "$tmp/bin/playerctl" <<'STUB'
#!/bin/sh
printf '%s\n' "$ART_URL"
STUB
cat > "$tmp/bin/curl" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "$CURL_LOG"
[ "${MOCK_FAIL:-0}" != 1 ] || exit 22
out=""
while [ "$#" -gt 0 ]; do
  if [ "$1" = -o ]; then out="$2"; shift 2; else shift; fi
done
[ -n "$out" ] || exit 2
printf 'mock artwork' > "$out"
STUB
chmod +x "$tmp/home/.config/eww/media-ctl" "$tmp/bin/playerctl" "$tmp/bin/curl"
export HOME="$tmp/home" PATH="$tmp/bin:$PATH" CURL_LOG="$tmp/curl.log"
script="$ROOT/config/eww/Player/scripts/music-art"

result="$(ART_URL='https://open.spotify.com/image/test' "$script")"
[[ "$result" == "$HOME/.cache/eww/cover/"*.img && -s "$result" ]]
grep -Fq 'https://i.scdn.co/image/test' "$CURL_LOG"
printf 'PASS: HTTPS artwork is downloaded to a stable cache path using the Spotify image host.\n'

: > "$CURL_LOG"
result="$(ART_URL='ftp://example.invalid/art.jpg' "$script")"
[[ "$result" == 'Main/images/default-music.svg' && ! -s "$CURL_LOG" ]]
printf 'PASS: unsupported artwork URL schemes are rejected without invoking curl.\n'

source_file="$tmp/local-art.png"
printf 'local artwork' > "$source_file"
: > "$CURL_LOG"
result="$(ART_URL="file://$source_file" "$script")"
[[ "$result" == "$source_file" && ! -s "$CURL_LOG" ]]
printf 'PASS: local file artwork remains supported without a network request.\n'

: > "$CURL_LOG"
result="$(ART_URL='https://example.invalid/broken.jpg' MOCK_FAIL=1 "$script")"
[[ "$result" == 'Main/images/default-music.svg' ]]
printf 'PASS: failed artwork requests return the fallback image.\n'
