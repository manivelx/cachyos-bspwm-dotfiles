#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
HOME_DIR="${HOME:?HOME is not set}"
STATE="$HOME_DIR/.local/state/cachyos-bspwm-dotfiles/sddm-orbital"
THEME_DIR=/usr/share/sddm/themes/orbital
DROPIN=/etc/sddm.conf.d/99-cachyos-bspwm-dotfiles-orbital.conf
MODE=dry-run
for arg in "$@"; do case "$arg" in --apply) MODE=apply ;; --rollback) MODE=rollback ;; --dry-run) MODE=dry-run ;; --help|-h) echo 'Usage: install-sddm-orbital.sh [--dry-run|--apply|--rollback]'; exit 0 ;; *) echo "Unknown option: $arg" >&2; exit 2 ;; esac; done
expected=$'[Theme]\nCurrent=orbital\n'
if [[ "$MODE" == dry-run ]]; then
  echo "Would install the bundled Orbital SDDM theme to $THEME_DIR if absent."
  echo "Would select it through $DROPIN, keeping a reversible backup."
  echo "Would not restart SDDM or change the display manager service."
  exit 0
fi
if [[ "$MODE" == apply ]]; then
  command -v sudo >/dev/null || { echo 'sudo is required for system SDDM files.' >&2; exit 1; }
  if [[ -r "$STATE/latest" ]]; then
    prior=$(<"$STATE/latest")
    if [[ -f "$prior/desired-dropin.conf" && -f "$DROPIN" ]] && cmp -s "$DROPIN" "$prior/desired-dropin.conf"; then
      echo 'Orbital SDDM is already selected by this installer; leaving it unchanged.'
      exit 0
    fi
  fi
  stamp=$(date +%Y%m%d-%H%M%S)
  backup="$STATE/backups/$stamp"
  mkdir -p "$backup"
  if [[ -e "$DROPIN" ]]; then sudo cp -a "$DROPIN" "$backup/previous-dropin.conf"; fi
  if [[ ! -d "$THEME_DIR" ]]; then
    sudo install -d "$THEME_DIR"
    sudo cp -a "$ROOT/assets/sddm/orbital/." "$THEME_DIR/"
    printf 'managed-by=cachyos-bspwm-dotfiles\n' > "$backup/theme-created.marker"
  fi
  printf '%s' "$expected" > "$backup/desired-dropin.conf"
  sudo install -D -m 0644 "$backup/desired-dropin.conf" "$DROPIN"
  printf '%s\n' "$backup" > "$STATE/latest"
  echo 'Orbital SDDM theme selected. Changes take effect at the next login screen; SDDM was not restarted.'
  echo "Rollback: bash \"$ROOT/scripts/install-sddm-orbital.sh\" --rollback"
  exit 0
fi

[[ -r "$STATE/latest" ]] || { echo 'No Orbital SDDM install record found.'; exit 1; }
backup=$(<"$STATE/latest")
[[ -d "$backup" ]] || { echo 'Orbital SDDM backup folder is missing.'; exit 1; }
safe_to_move_theme=0
if [[ -f "$DROPIN" ]] && cmp -s "$DROPIN" "$backup/desired-dropin.conf"; then
  sudo unlink "$DROPIN"
  if [[ -f "$backup/previous-dropin.conf" ]]; then sudo install -D -m 0644 "$backup/previous-dropin.conf" "$DROPIN"; fi
  safe_to_move_theme=1
  echo 'Restored previous SDDM theme selection.'
else
  echo 'Left the SDDM config unchanged because it no longer matches this install.'
fi
if [[ "$safe_to_move_theme" == 1 && -f "$backup/theme-created.marker" && -f "$THEME_DIR/Main.qml" ]]; then
  sudo mv "$THEME_DIR" "$backup/orbital-theme"
  echo 'Moved the theme installed by this repo into the retained rollback folder.'
fi
echo 'No SDDM restart was performed.'
