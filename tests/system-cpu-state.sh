#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/home" "$tmp/proc"
proc="$tmp/proc/stat"
script="$ROOT/config/eww/Main/scripts/system"
export HOME="$tmp/home" MR_EWW_PROC_STAT="$proc"

printf 'cpu 100 0 50 800 10 5 5 0 0 0\n' > "$proc"
first="$("$script" --cpu)"
[[ "$first" == '?' ]]
state="$HOME/.cache/eww/system-cpu-state"
[[ -f "$state" && ! -L "$state" ]]
[[ "$(stat -c '%a' "$state")" == 600 ]]
printf 'PASS: CPU baseline is stored in a private per-user cache file.\n'

printf 'cpu 120 0 60 900 20 5 5 0 0 0\n' > "$proc"
second="$("$script" --cpu)"
[[ "$second" == 21 ]]
printf 'PASS: CPU usage is calculated from successive valid samples.\n'

third="$("$script" --cpu)"
[[ "$third" == '?' ]]
printf 'PASS: zero-delta samples are handled without division-by-zero errors.\n'

grep -Fq 'cpu_file="$HOME/.cache/eww/system-cpu-state"' "$script"
! grep -Fq 'cpuFile="/tmp/.cpu_usage"' "$script"
printf 'PASS: telemetry no longer targets the predictable shared /tmp path.\n'
