#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin"
export CURL_LOG="$tmp/curl.log"

cat > "$tmp/bin/gh" <<'STUB'
#!/bin/sh
exit 1
STUB
cat > "$tmp/bin/curl" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "$CURL_LOG"
[ "${CURL_FAIL:-0}" = 1 ] && exit 22
printf '%s\n' '[{"unread":true},{"unread":false},{"unread":true}]'
STUB
chmod +x "$tmp/bin/gh" "$tmp/bin/curl"
export PATH="$tmp/bin:/usr/bin:/bin"

result="$(GITHUB_TOKEN='test-token' "$ROOT/config/polybar/scripts/github")"
[[ "$result" == 2 ]] || {
  printf 'FAIL: expected two unread notifications, got %s.\n' "$result" >&2
  exit 1
}
grep -Fq 'Authorization: Bearer test-token' "$CURL_LOG" || {
  printf 'FAIL: token was not passed using an Authorization header.\n' >&2
  exit 1
}
[[ "$result" != *test-token* ]] || {
  printf 'FAIL: token leaked into script output.\n' >&2
  exit 1
}
printf 'PASS: GitHub counter uses the configured token and counts unread notifications.\n'

before="$(wc -l < "$CURL_LOG")"
result="$(GITHUB_TOKEN= "$ROOT/config/polybar/scripts/github")"
after="$(wc -l < "$CURL_LOG")"
[[ "$result" == 0 && "$before" == "$after" ]] || {
  printf 'FAIL: unauthenticated counter should return zero without making a request.\n' >&2
  exit 1
}
printf 'PASS: missing credentials fail closed without contacting GitHub.\n'

result="$(GITHUB_TOKEN='test-token' CURL_FAIL=1 "$ROOT/config/polybar/scripts/github")"
[[ "$result" == 0 ]] || {
  printf 'FAIL: network errors should return zero, got %s.\n' "$result" >&2
  exit 1
}
printf 'PASS: GitHub API failures are handled without breaking Polybar.\n'
