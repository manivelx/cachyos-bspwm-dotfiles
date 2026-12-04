#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home/.cache"

cat > "$tmp/bin/playerctl" <<'STUB'
#!/bin/sh
printf '%s\n' 'https://open.spotify.com/image/test-cover'
STUB
cat > "$tmp/bin/curl" <<'STUB'
#!/bin/sh
[ "${CURL_FAIL:-0}" = 1 ] && exit 22
out=''
url=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    http://*|https://*) url="$1"; shift ;;
    *) shift ;;
  esac
done
printf '%s\n' "$url" > "$CURL_URL_LOG"
printf 'fake-cover-data\n' > "$out"
STUB
chmod +x "$tmp/bin/playerctl" "$tmp/bin/curl"
export HOME="$tmp/home"
export PATH="$tmp/bin:/usr/bin:/bin"
export CURL_URL_LOG="$tmp/curl-url.log"

awk '/^\[spotify\]$/{inside=1;next} /^\[/{inside=0} inside' "$ROOT/config/dunst/dunstrc" | grep -Fq 'appname = "Spotify"' || {
  printf 'FAIL: Dunst Spotify artwork rule is not scoped to Spotify.\n' >&2
  exit 1
}
printf 'PASS: Dunst Spotify artwork rule matches Spotify only.\n'

grep -Fq 'script = canberra-gtk-play -i message-new-instant' "$ROOT/config/dunst/dunstrc" || {
  printf 'FAIL: normal notification sound hook is missing.\n' >&2
  exit 1
}
grep -Fq 'script = canberra-gtk-play -i dialog-warning' "$ROOT/config/dunst/dunstrc" || {
  printf 'FAIL: critical notification sound hook is missing.\n' >&2
  exit 1
}
grep -Eq '^[[:space:]]*easyeffects libcanberra gtk3' "$ROOT/scripts/packages.sh" || {
  printf 'FAIL: libcanberra dependency is missing from the package set.\n' >&2
  exit 1
}
printf 'PASS: Dunst sound hooks and their libcanberra dependency are configured.\n'

"$ROOT/home/.scripts/music-art"
[[ -s "$HOME/.cache/temp.png" ]] || {
  printf 'FAIL: Spotify artwork was not written to the configured Dunst icon path.\n' >&2
  exit 1
}
grep -Fxq 'https://i.scdn.co/image/test-cover' "$CURL_URL_LOG" || {
  printf 'FAIL: Spotify artwork URL was not normalized.\n' >&2
  exit 1
}
grep -Fxq 'fake-cover-data' "$HOME/.cache/temp.png" || {
  printf 'FAIL: cached artwork content is incorrect.\n' >&2
  exit 1
}
printf 'PASS: artwork downloader writes the stable cache file using a bounded request.\n'

printf 'previous-cover\n' > "$HOME/.cache/temp.png"
if CURL_FAIL=1 "$ROOT/home/.scripts/music-art"; then :; fi
grep -Fxq 'previous-cover' "$HOME/.cache/temp.png" || {
  printf 'FAIL: failed download replaced the previous artwork cache.\n' >&2
  exit 1
}
printf 'PASS: failed artwork downloads preserve the previous cache.\n'
