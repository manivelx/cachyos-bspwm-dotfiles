#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp_home="$(mktemp -d)"
tmp_runtime="$(mktemp -d)"
trap 'rm -rf -- "$tmp_home" "$tmp_runtime"' EXIT
export HOME="$tmp_home" XDG_RUNTIME_DIR="$tmp_runtime"

# shellcheck source=scripts/packages.sh
source "$ROOT/scripts/packages.sh"

command -v pacman >/dev/null 2>&1 || {
  echo "ERROR: pacman is required; run this check on Arch/CachyOS." >&2
  exit 2
}
command -v paru >/dev/null 2>&1 || {
  echo "ERROR: paru is required to validate the AUR package list." >&2
  exit 2
}

failed=0
printf '%s\n' 'Checking sync-repository packages...'
for package in "${packages[@]}"; do
  if pacman -Si -- "$package" >/dev/null 2>&1; then
    printf 'SYNC OK: %s\n' "$package"
  else
    printf 'SYNC MISSING: %s\n' "$package"
    failed=1
  fi
done

printf '%s\n' 'Checking AUR/repository packages...'
for package in "${aur_packages[@]}"; do
  if paru -Si -- "$package" >/dev/null 2>&1; then
    printf 'AUR OK: %s\n' "$package"
  else
    printf 'AUR MISSING: %s\n' "$package"
    failed=1
  fi
done

if [[ " ${packages[*]} " == *" bspwm "* && " ${aur_packages[*]} " == *" bspwm-rounded-corners-git "* ]]; then
  printf '%s\n' 'CONFLICT: stock bspwm and bspwm-rounded-corners-git are both requested.'
  printf '%s\n' 'OWNER DECISION REQUIRED: choose one package before running install.sh --apply.'
  failed=1
fi

if (( failed )); then
  printf '%s\n' 'Package audit failed; resolve every reported item before installation.' >&2
  exit 1
fi
printf '%s\n' 'Package audit passed.'
