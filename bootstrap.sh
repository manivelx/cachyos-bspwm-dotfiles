#!/usr/bin/env bash
set -Eeuo pipefail

repo_url="https://github.com/manivelx/cachyos-bspwm-dotfiles.git"
install_dir="${XDG_DATA_HOME:-$HOME/.local/share}/cachyos-bspwm-dotfiles"

if [[ "${1:-}" == --help || "${1:-}" == -h ]]; then
  echo 'Usage: curl -fsSL https://raw.githubusercontent.com/manivelx/cachyos-bspwm-dotfiles/main/bootstrap.sh | bash -s -- [--apply] [installer options]'
  echo 'Without --apply, downloads/updates the repo and displays the install dry-run.'
  exit 0
fi

args=()
apply=0
for arg in "$@"; do
  [[ "$arg" == --apply ]] && apply=1
  args+=("$arg")
done

if [[ -d "$install_dir/.git" ]]; then
  current_remote="$(git -C "$install_dir" remote get-url origin 2>/dev/null || true)"
  if [[ "$current_remote" != "$repo_url" ]]; then
    echo "Refusing to update a different repository at $install_dir" >&2
    exit 1
  fi
  git -C "$install_dir" fetch origin main
  git -C "$install_dir" checkout main
  git -C "$install_dir" merge --ff-only origin/main
elif [[ -e "$install_dir" ]]; then
  echo "Install directory exists but is not this Git repository: $install_dir" >&2
  exit 1
else
  mkdir -p "$(dirname "$install_dir")"
  git clone --branch main --single-branch "$repo_url" "$install_dir"
fi

if (( apply )); then
  bash "$install_dir/install.sh" "${args[@]}"
else
  bash "$install_dir/install.sh" "${args[@]}"
  echo
  echo "Review the plan above. To apply in one command, rerun bootstrap.sh with --apply."
fi
