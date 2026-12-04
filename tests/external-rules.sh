#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin"
log="$tmp/xprop.log"

cat > "$tmp/bin/xprop" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$XPROP_LOG"
case "${XPROP_CLASS:-}" in
  firefox) printf 'WM_CLASS(STRING) = "Toolkit", "firefox"\n' ;;
  spotify) printf 'WM_CLASS(STRING) = "spotify", "Spotify"\n' ;;
  *) printf 'WM_CLASS(STRING) = "ordinary", "terminal"\n' ;;
esac
STUB
chmod +x "$tmp/bin/xprop"
export PATH="$tmp/bin:$PATH" XPROP_LOG="$log"
script="$ROOT/config/bspwm/scripts/external-rules"

result="$(XPROP_CLASS=firefox "$script" 0x1234 '' '' '')"
[[ "$result" == 'state=floating sticky=on' ]]
printf 'PASS: fallback WM_CLASS parsing applies the Firefox Toolkit rule.\n'

result="$(XPROP_CLASS=spotify "$script" 0x1234 '' '' '')"
[[ "$result" == 'state=floating' ]]
printf 'PASS: fallback WM_CLASS parsing applies the Spotify rule.\n'

: > "$log"
"$script" '$(touch /tmp/external-rules-injected)' '' '' '' >/dev/null
[[ ! -s "$log" ]]
printf 'PASS: invalid window IDs are rejected before calling xprop.\n'

result="$("$script" 0x1234 firefox Toolkit '')"
[[ "$result" == 'state=floating sticky=on' ]]
printf 'PASS: BSPWM-provided Firefox class and instance remain supported.\n'
