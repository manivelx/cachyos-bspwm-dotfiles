#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home"
mkdir -p -- "$tmp/bin" "$tmp/stubs"
cp -- "$ROOT/config/eww/Player/scripts/lyrics.py" "$tmp/lyrics.py"

cat > "$tmp/bin/playerctl" <<'STUB'
#!/usr/bin/env bash
case "${1:-} ${2:-}" in
  "metadata title") printf 'Test Song\n' ;;
  "metadata artist") printf 'Test Artist\n' ;;
  *) exit 1 ;;
esac
STUB
cat > "$tmp/stubs/requests.py" <<'STUB'
import os

class RequestException(Exception):
    pass

class Response:
    def raise_for_status(self):
        return None

    def json(self):
        return [
            {"time": 5000, "words": "First line"},
            {"time": 70000, "words": "Second line"},
        ]

def get(url, timeout):
    assert timeout == (3, 8)
    if os.environ.get("LYRICS_FAIL") == "1":
        raise RequestException("simulated network failure")
    return Response()
STUB
chmod +x "$tmp/bin/playerctl"
export PATH="$tmp/bin:$PATH"
export PYTHONPATH="$tmp/stubs"

python3 "$tmp/lyrics.py"
lrc="$HOME/.lyrics/Test Artist - Test Song.lrc"
[[ -f "$lrc" ]] || {
  printf 'FAIL: successful lyric response did not create an LRC file.\n' >&2
  exit 1
}
grep -Fxq '[00:05.00] First line' "$lrc"
grep -Fxq '[01:10.00] Second line' "$lrc"
printf 'PASS: lyric timestamps are track-relative and correctly formatted.\n'

rm -f -- "$lrc"
export LYRICS_FAIL=1
python3 "$tmp/lyrics.py"
[[ ! -e "$lrc" ]] || {
  printf 'FAIL: failed network request left an empty cache file that blocks retries.\n' >&2
  exit 1
}
printf 'PASS: network failure leaves no poisoned lyric cache file.\n'
