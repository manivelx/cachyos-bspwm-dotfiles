#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
HOME_DIR="${HOME:?HOME is not set}"
STATE="$HOME_DIR/.local/state/cachyos-bspwm-dotfiles"
STAMP="$(date +%Y%m%d-%H%M%S)"
MODE="dry-run"
WITH_PACKAGES=1
WITH_SDDM_ORBITAL=1

usage() {
  cat <<'USAGE'
CachyOS BSPWM dotfiles installer

Usage:
  bash install.sh                 Show the planned changes (default)
  bash install.sh --apply         Install packages, back up conflicts, link configs
  bash install.sh --rollback      Undo managed links and restore latest backups
  bash install.sh --apply --no-packages
  bash install.sh --apply --no-orbital-sddm
  bash install.sh --help

Backups are retained under ~/.local/state/cachyos-bspwm-dotfiles/backups.
The installer does not edit boot, kernel, GPU driver, GRUB, EDID, or unrelated services.
By default it selects the bundled Orbital SDDM theme; use --no-orbital-sddm to leave SDDM unchanged.
USAGE
}

for arg in "$@"; do
  case "$arg" in
    --apply) MODE=apply ;;
    --rollback) MODE=rollback ;;
    --dry-run) MODE=dry-run ;;
    --no-packages) WITH_PACKAGES=0 ;;
    --orbital-sddm) WITH_SDDM_ORBITAL=1 ;;
    --no-orbital-sddm) WITH_SDDM_ORBITAL=0 ;;
    --help|-h) usage; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; usage >&2; exit 2 ;;
  esac
done

manifest="$STATE/manifest.tsv"
latest="$STATE/latest-manifest"

if [[ "$MODE" == rollback ]]; then
  [[ -r "$latest" ]] || { echo "No install record found at $STATE"; exit 1; }
  manifest="$(<"$latest")"
  [[ -r "$manifest" ]] || { echo "Install record is missing: $manifest"; exit 1; }
  stamp="$(basename "$manifest" .tsv)"
  while IFS="$(printf '\011')" read -r dest src; do
    [[ -n "\${dest:-}" && -n "\${src:-}" ]] || continue
    expected="$ROOT/$src"
    managed=0
    if [[ "$src" == @rendered:* ]]; then
      template="${src#@rendered:}"
      if [[ -f "$dest" ]] && cmp -s "$dest" <(sed "s|@HOME@|$HOME_DIR|g" "$ROOT/$template"); then managed=1; fi
    elif [[ -L "$dest" && "$(readlink -- "$dest")" == "$expected" ]]; then
      managed=1
    fi
    if [[ "$managed" == 1 ]]; then
      if [[ "${DRY_RUN:-0}" == 1 ]]; then echo "Would undo $dest"; continue; fi
      unlink -- "$dest"
      rel="${dest#"$HOME_DIR"/}"
      backup=""
      while IFS= read -r candidate; do
        if [[ -e "$candidate/$rel" || -L "$candidate/$rel" ]]; then backup="$candidate/$rel"; break; fi
      done < <(find "$STATE/backups" -mindepth 1 -maxdepth 1 -type d -print 2>/dev/null | sort -r)
      if [[ -n "$backup" ]]; then
        mkdir -p -- "$(dirname -- "$dest")"
        mv -- "$backup" "$dest"
        echo "Restored $dest"
      else
        echo "Removed managed entry $dest"
      fi
    else
      echo "Left unchanged (not the installed entry): $dest"
    fi
  done < "$manifest"
  if [[ -s "$STATE/dconf-plank.original.ini" ]] && command -v dconf >/dev/null; then
    dconf load /net/launchpad/plank/ < "$STATE/dconf-plank.original.ini" || echo "Could not restore Plank settings automatically."
  fi
  accent_backup="$STATE/backups/$stamp/gsettings-accent.original"
  if [[ -r "$accent_backup" ]] && command -v gsettings >/dev/null; then
    original_accent="$(<"$accent_backup")"
    if [[ "$original_accent" != __unset__ ]]; then
      original_accent="${original_accent#\'}"; original_accent="${original_accent%\'}"
      gsettings set org.gnome.desktop.interface accent-color "$original_accent" || echo "Could not restore GNOME accent color automatically."
    else
      gsettings reset org.gnome.desktop.interface accent-color || echo "Could not reset GNOME accent color automatically."
    fi
  fi
  sddm_marker="$STATE/backups/$stamp/sddm-orbital-backup-path"
  if [[ -r "$sddm_marker" && -r "$STATE/sddm-orbital/latest" ]]; then
    expected_sddm="$(<"$sddm_marker")"
    current_sddm="$(<"$STATE/sddm-orbital/latest")"
    if [[ -n "$expected_sddm" && "$current_sddm" == "$expected_sddm" ]]; then
      bash "$ROOT/scripts/install-sddm-orbital.sh" --rollback
    else
      echo "Left SDDM unchanged because its state changed after this install."
    fi
  fi
  echo "Rollback finished. Backups are retained."
  exit 0
fi

source "$ROOT/scripts/packages.sh"

if [[ "$MODE" == dry-run ]]; then
  printf 'Dry run. Repository: %s\n' "$ROOT"
  printf 'Would install %d CachyOS packages%s.\n' "${#packages[@]}" "$([[ $WITH_PACKAGES == 1 ]] && echo ' and AUR packages' || echo '')"
  printf 'Would back up conflicts and link %s configuration files/assets.\n' "$(find "$ROOT/config" "$ROOT/home" -type f | wc -l)"
  if [[ "$WITH_SDDM_ORBITAL" == 1 ]]; then printf 'Would preserve kernel, driver, boot, GRUB, EDID, and unrelated config; SDDM Orbital would be added with backup.\n'; else printf 'Would preserve kernel, driver, boot, GRUB, EDID, SDDM, and existing unrelated config.\n'; fi
  printf 'Apply with: bash "%s/install.sh" --apply [--no-orbital-sddm]\n' "$ROOT"
  exit 0
fi

[[ "$(uname -s)" == Linux && -x "$(command -v pacman || true)" ]] || { echo "This installer requires CachyOS/Arch Linux and pacman." >&2; exit 1; }
if [[ "$WITH_PACKAGES" == 1 ]]; then
  # This fork replaces stock bspwm; never let paru silently choose which one to remove.
  if [[ " ${packages[*]} " == *" bspwm "* && " ${aur_packages[*]} " == *" bspwm-rounded-corners-git "* ]]; then
    echo "Package conflict requires an owner decision: choose stock bspwm or bspwm-rounded-corners-git." >&2
    exit 1
  fi

  # Do not let one unavailable sync-repository name abort the complete transaction.
  sync_packages=()
  missing_sync_packages=()
  for package in "${packages[@]}"; do
    if pacman -Si -- "$package" >/dev/null 2>&1; then
      sync_packages+=("$package")
    else
      missing_sync_packages+=("$package")
    fi
  done

  if (( ${#missing_sync_packages[@]} )); then
    printf 'WARNING: unavailable from configured pacman repositories (skipped): %s\\n' "${missing_sync_packages[*]}" >&2
  fi
  if (( ${#sync_packages[@]} )); then
    sudo pacman -S --needed "${sync_packages[@]}"
  fi

  if ! command -v paru >/dev/null; then
    echo "paru is required to install AUR packages but is not available." >&2
    exit 1
  fi

  aur_available=()
  missing_aur_packages=()
  for package in "${aur_packages[@]}"; do
    if paru -Si -- "$package" >/dev/null 2>&1; then
      aur_available+=("$package")
    else
      missing_aur_packages+=("$package")
    fi
  done
  if (( ${#missing_aur_packages[@]} )); then
    printf 'WARNING: unavailable from configured repositories/AUR (skipped): %s\\n' "${missing_aur_packages[*]}" >&2
  fi

  if (( ${#aur_available[@]} )); then
    paru -S --needed "${aur_available[@]}"
  fi
fi

mkdir -p "$STATE/backups/$STAMP"
backup_dir="$STATE/backups/$STAMP"
manifest="$STATE/manifests/$STAMP.tsv"
mkdir -p "$(dirname "$manifest")"
: > "$manifest"
if command -v gsettings >/dev/null && gsettings list-keys org.gnome.desktop.interface 2>/dev/null | grep -qx accent-color; then
  gsettings get org.gnome.desktop.interface > "$backup_dir/gsettings-accent.original" || printf '__unset__\n' > "$backup_dir/gsettings-accent.original"
  gsettings set org.gnome.desktop.interface accent-color 'slate' || echo "Could not set the GNOME accent color to slate."
fi
printf '%s\n' "$manifest" > "$latest"

place_link() {
  local src="$1" dest="$2" expected rel backup
  expected="$ROOT/$src"
  if [[ -L "$dest" && "$(readlink -- "$dest")" == "$expected" ]]; then
    printf '%s\t%s\n' "$dest" "$src" >> "$manifest"
    return
  fi
  mkdir -p -- "$(dirname -- "$dest")"
  if [[ -e "$dest" || -L "$dest" ]]; then
    rel="${dest#"$HOME_DIR"/}"
    backup="$backup_dir/$rel"
    mkdir -p -- "$(dirname -- "$backup")"
    mv -- "$dest" "$backup"
    echo "Backed up $dest"
  fi
  ln -s -- "$expected" "$dest"
  printf '%s\t%s\n' "$dest" "$src" >> "$manifest"
  echo "Linked $dest"
}

place_rendered() {
  local src="$1" dest="$2" rel backup
  mkdir -p -- "$(dirname -- "$dest")"
  if [[ -f "$dest" ]] && cmp -s "$dest" <(sed "s|@HOME@|$HOME_DIR|g" "$ROOT/$src"); then
    printf '%s\t@rendered:%s\n' "$dest" "$src" >> "$manifest"
    return
  fi
  if [[ -e "$dest" || -L "$dest" ]]; then
    rel="${dest#"$HOME_DIR"/}"
    backup="$backup_dir/$rel"
    mkdir -p -- "$(dirname -- "$backup")"
    mv -- "$dest" "$backup"
    echo "Backed up $dest"
  fi
  sed "s|@HOME@|$HOME_DIR|g" "$ROOT/$src" > "$dest"
  printf '%s\t@rendered:%s\n' "$dest" "$src" >> "$manifest"
  echo "Installed portable settings at $dest"
}

# Runtime state must be a per-user file, never a symlink into the Git checkout.
# Existing state is preserved; old managed symlinks are detached with their
# current contents before applications can write to them.
place_runtime_state() {
  local src="$1" dest="$2" expected target tmp
  expected="$ROOT/$src"
  mkdir -p -- "$(dirname -- "$dest")"

  if [[ -L "$dest" ]]; then
    target="$(readlink -f -- "$dest" 2>/dev/null || true)"
    if [[ "$target" == "$expected" ]]; then
      tmp="$(mktemp "${dest}.runtime.XXXXXX")"
      cp -L -- "$dest" "$tmp"
      mv -f -- "$tmp" "$dest"
      echo "Detached runtime state from repository: $dest"
    else
      echo "Preserved unrelated runtime-state symlink: $dest"
    fi
  elif [[ ! -e "$dest" ]]; then
    cp -- "$expected" "$dest"
    echo "Initialized runtime state: $dest"
  fi
}

while IFS= read -r -d '' file; do
  rel="${file#"$ROOT"/}"
  case "$rel" in
    config/qt5ct/qt5ct.conf|config/qt6ct/qt6ct.conf|config/jgmenu/prepend.csv|config/flameshot/flameshot.ini|config/autostart/com.abdownloadmanager.desktop|config/eww/Player/status/eq-status|config/eww/Player/status/ly-status|config/eww/Player/status/vz-status|config/eww/System-Menu/scripts/tips/tips-lock|config/polybar/scripts/tray-status) continue ;;
  esac
  place_link "$rel" "$HOME_DIR/.config/${rel#config/}"
done < <(find "$ROOT/config" -type f -print0 | sort -z)
place_rendered config/qt5ct/qt5ct.conf "$HOME_DIR/.config/qt5ct/qt5ct.conf"
place_rendered config/qt6ct/qt6ct.conf "$HOME_DIR/.config/qt6ct/qt6ct.conf"
place_rendered config/jgmenu/prepend.csv "$HOME_DIR/.config/jgmenu/prepend.csv"
place_rendered config/flameshot/flameshot.ini "$HOME_DIR/.config/flameshot/flameshot.ini"
place_rendered config/autostart/com.abdownloadmanager.desktop "$HOME_DIR/.config/autostart/com.abdownloadmanager.desktop"

place_runtime_state config/eww/Player/status/eq-status "$HOME_DIR/.config/eww/Player/status/eq-status"
place_runtime_state config/eww/Player/status/ly-status "$HOME_DIR/.config/eww/Player/status/ly-status"
place_runtime_state config/eww/Player/status/vz-status "$HOME_DIR/.config/eww/Player/status/vz-status"
place_runtime_state config/eww/System-Menu/scripts/tips/tips-lock "$HOME_DIR/.config/eww/System-Menu/scripts/tips/tips-lock"
place_runtime_state config/polybar/scripts/tray-status "$HOME_DIR/.config/polybar/scripts/tray-status"

while IFS= read -r -d '' file; do
  rel="${file#"$ROOT"/}"
  place_link "$rel" "$HOME_DIR/${rel#home/}"
done < <(find "$ROOT/home" -type f -print0 | sort -z)

place_link assets/plank/themes/Black "$HOME_DIR/.local/share/plank/themes/Black"
place_link assets/qylock/themes/clockwork/orbital "$HOME_DIR/.local/share/qylock/themes/clockwork/orbital"
place_link assets/quickshell-lockscreen "$HOME_DIR/.local/share/quickshell-lockscreen"
place_link themes/MR-Black "$HOME_DIR/.themes/MR-Black"
place_link icons/Bibata-Modern-Mono "$HOME_DIR/.local/share/icons/Bibata-Modern-Mono"
while IFS= read -r -d '' icon_dir; do
  rel="${icon_dir#"$ROOT/icons/Papirus-Dark-Dynamic-Light-e6c36c/"}"
  place_link "icons/Papirus-Dark-Dynamic-Light-e6c36c/$rel" "$HOME_DIR/.local/share/icons/Papirus-Dark/$rel"
done < <(find "$ROOT/icons/Papirus-Dark-Dynamic-Light-e6c36c" -mindepth 2 -maxdepth 2 -type d \( -name places -o -name mimetypes \) -print0 | sort -z)
while IFS= read -r -d '' app_dir; do
  rel="${app_dir#"$ROOT/"}"
  place_link "$rel" "$HOME_DIR/.local/share/icons/Papirus-Dark/${rel#icons/Papirus-Dark-Dynamic-Light-e6c36c/}"
done < <(find "$ROOT/icons/Papirus-Dark-Dynamic-Light-e6c36c" -mindepth 2 -maxdepth 2 -type l -name apps -print0 | sort -z)
place_link assets/MR-Black.colors "$HOME_DIR/.local/share/color-schemes/MR-Black.colors"
place_link assets/kde/syntax-highlighting/MR-Black.theme "$HOME_DIR/.local/share/org.kde.syntax-highlighting/themes/MR-Black.theme"
place_link assets/fonts/Poppins "$HOME_DIR/.local/share/fonts/MR-Desktop-Poppins"
place_link "assets/fonts/Big-John/BIG JOHN.otf" "$HOME_DIR/.local/share/fonts/BIG JOHN.otf"
for font in "$ROOT"/assets/fonts/icons/*.ttf; do
  [[ -e "$font" ]] || continue
  place_link "${font#"$ROOT"/}" "$HOME_DIR/.local/share/fonts/MR-Desktop-Icons/$(basename "$font")"
done

# Render Qt color-scheme path for this account (tracked source remains portable).
for qtconf in "$HOME_DIR/.config/qt5ct/qt5ct.conf" "$HOME_DIR/.config/qt6ct/qt6ct.conf"; do
  : # Rendered at install time by place_rendered below.
done
if command -v dconf >/dev/null; then
  if [[ ! -e "$STATE/dconf-plank.original.ini" ]]; then dconf dump /net/launchpad/plank/ > "$STATE/dconf-plank.original.ini" || true; fi
  dconf load /net/launchpad/plank/ < "$ROOT/assets/plank/dconf.ini" || echo "Could not apply Plank settings automatically."
fi
fc-cache -f "$HOME_DIR/.local/share/fonts" >/dev/null 2>&1 || true
if command -v fc-match >/dev/null && ! fc-match -f '%{family}' 'Sofia Pro' 2>/dev/null | grep -q 'Sofia Pro'; then
  echo "Sofia Pro is not installed. Add your licensed Sofia Pro font files to ~/.local/share/fonts and run fc-cache -f ~/.local/share/fonts to match the reference desktop."
fi
printf '%s\n' "$manifest" > "$latest"
echo
echo "Install complete. Sign out and select BSPWM in SDDM to start the session."
echo "Rollback with: bash \"$ROOT/install.sh\" --rollback"
echo "Existing configs and dconf snapshots remain in: $STATE/backups/$STAMP"
if [[ "$WITH_SDDM_ORBITAL" == 1 ]]; then
  sddm_latest="$STATE/sddm-orbital/latest"
  sddm_before=""
  [[ -r "$sddm_latest" ]] && sddm_before="$(<"$sddm_latest")"
  bash "$ROOT/scripts/install-sddm-orbital.sh" --apply
  sddm_after=""
  [[ -r "$sddm_latest" ]] && sddm_after="$(<"$sddm_latest")"
  if [[ -n "$sddm_after" && "$sddm_after" != "$sddm_before" ]]; then
    printf '%s\\n' "$sddm_after" > "$backup_dir/sddm-orbital-backup-path"
  fi
fi
\t' read -r dest src; do
    [[ -n "${dest:-}" && -n "${src:-}" ]] || continue
    expected="$ROOT/$src"
    managed=0
    if [[ "$src" == @rendered:* ]]; then
      template="${src#@rendered:}"
      if [[ -f "$dest" ]] && cmp -s "$dest" <(sed "s|@HOME@|$HOME_DIR|g" "$ROOT/$template"); then managed=1; fi
    elif [[ -L "$dest" && "$(readlink -- "$dest")" == "$expected" ]]; then
      managed=1
    fi
    if [[ "$managed" == 1 ]]; then
      if [[ "${DRY_RUN:-0}" == 1 ]]; then echo "Would undo $dest"; continue; fi
      unlink -- "$dest"
      rel="${dest#"$HOME_DIR"/}"
      backup=""
      while IFS= read -r candidate; do
        if [[ -e "$candidate/$rel" || -L "$candidate/$rel" ]]; then backup="$candidate/$rel"; break; fi
      done < <(find "$STATE/backups" -mindepth 1 -maxdepth 1 -type d -print 2>/dev/null | sort -r)
      if [[ -n "$backup" ]]; then
        mkdir -p -- "$(dirname -- "$dest")"
        mv -- "$backup" "$dest"
        echo "Restored $dest"
      else
        echo "Removed managed entry $dest"
      fi
    else
      echo "Left unchanged (not the installed entry): $dest"
    fi
  done < "$manifest"
  if [[ -s "$STATE/dconf-plank.original.ini" ]] && command -v dconf >/dev/null; then
    dconf load /net/launchpad/plank/ < "$STATE/dconf-plank.original.ini" || echo "Could not restore Plank settings automatically."
  fi
  stamp="$(basename "$manifest" .tsv)"
  accent_backup="$STATE/backups/$stamp/gsettings-accent.original"
  if [[ -r "$accent_backup" ]] && command -v gsettings >/dev/null; then
    original_accent="$(<"$accent_backup")"
    if [[ "$original_accent" != __unset__ ]]; then
      original_accent="${original_accent#\'}"; original_accent="${original_accent%\'}"
      gsettings set org.gnome.desktop.interface accent-color "$original_accent" || echo "Could not restore GNOME accent color automatically."
    else
      gsettings reset org.gnome.desktop.interface accent-color || echo "Could not reset GNOME accent color automatically."
    fi
  fi
  if [[ -r "$STATE/sddm-orbital/latest" ]]; then bash "$ROOT/scripts/install-sddm-orbital.sh" --rollback; fi
  echo "Rollback finished. Backups are retained."
  exit 0
fi

source "$ROOT/scripts/packages.sh"

if [[ "$MODE" == dry-run ]]; then
  printf 'Dry run. Repository: %s\n' "$ROOT"
  printf 'Would install %d CachyOS packages%s.\n' "${#packages[@]}" "$([[ $WITH_PACKAGES == 1 ]] && echo ' and AUR packages' || echo '')"
  printf 'Would back up conflicts and link %s configuration files/assets.\n' "$(find "$ROOT/config" "$ROOT/home" -type f | wc -l)"
  if [[ "$WITH_SDDM_ORBITAL" == 1 ]]; then printf 'Would preserve kernel, driver, boot, GRUB, EDID, and unrelated config; SDDM Orbital would be added with backup.\n'; else printf 'Would preserve kernel, driver, boot, GRUB, EDID, SDDM, and existing unrelated config.\n'; fi
  printf 'Apply with: bash "%s/install.sh" --apply [--no-orbital-sddm]\n' "$ROOT"
  exit 0
fi

[[ "$(uname -s)" == Linux && -x "$(command -v pacman || true)" ]] || { echo "This installer requires CachyOS/Arch Linux and pacman." >&2; exit 1; }
if [[ "$WITH_PACKAGES" == 1 ]]; then
  # This fork replaces stock bspwm; never let paru silently choose which one to remove.
  if [[ " ${packages[*]} " == *" bspwm "* && " ${aur_packages[*]} " == *" bspwm-rounded-corners-git "* ]]; then
    echo "Package conflict requires an owner decision: choose stock bspwm or bspwm-rounded-corners-git." >&2
    exit 1
  fi

  # Do not let one unavailable sync-repository name abort the complete transaction.
  sync_packages=()
  missing_sync_packages=()
  for package in "${packages[@]}"; do
    if pacman -Si -- "$package" >/dev/null 2>&1; then
      sync_packages+=("$package")
    else
      missing_sync_packages+=("$package")
    fi
  done

  if (( ${#missing_sync_packages[@]} )); then
    printf 'WARNING: unavailable from configured pacman repositories (skipped): %s\\n' "${missing_sync_packages[*]}" >&2
  fi
  if (( ${#sync_packages[@]} )); then
    sudo pacman -S --needed "${sync_packages[@]}"
  fi

  if ! command -v paru >/dev/null; then
    echo "paru is required to install AUR packages but is not available." >&2
    exit 1
  fi

  aur_available=()
  missing_aur_packages=()
  for package in "${aur_packages[@]}"; do
    if paru -Si -- "$package" >/dev/null 2>&1; then
      aur_available+=("$package")
    else
      missing_aur_packages+=("$package")
    fi
  done
  if (( ${#missing_aur_packages[@]} )); then
    printf 'WARNING: unavailable from configured repositories/AUR (skipped): %s\\n' "${missing_aur_packages[*]}" >&2
  fi

  if (( ${#aur_available[@]} )); then
    paru -S --needed "${aur_available[@]}"
  fi
fi

mkdir -p "$STATE/backups/$STAMP"
backup_dir="$STATE/backups/$STAMP"
manifest="$STATE/manifests/$STAMP.tsv"
mkdir -p "$(dirname "$manifest")"
: > "$manifest"
if command -v gsettings >/dev/null && gsettings list-keys org.gnome.desktop.interface 2>/dev/null | grep -qx accent-color; then
  gsettings get org.gnome.desktop.interface > "$backup_dir/gsettings-accent.original" || printf '__unset__\n' > "$backup_dir/gsettings-accent.original"
  gsettings set org.gnome.desktop.interface accent-color 'slate' || echo "Could not set the GNOME accent color to slate."
fi
printf '%s\n' "$manifest" > "$latest"

place_link() {
  local src="$1" dest="$2" expected rel backup
  expected="$ROOT/$src"
  if [[ -L "$dest" && "$(readlink -- "$dest")" == "$expected" ]]; then
    printf '%s\t%s\n' "$dest" "$src" >> "$manifest"
    return
  fi
  mkdir -p -- "$(dirname -- "$dest")"
  if [[ -e "$dest" || -L "$dest" ]]; then
    rel="${dest#"$HOME_DIR"/}"
    backup="$backup_dir/$rel"
    mkdir -p -- "$(dirname -- "$backup")"
    mv -- "$dest" "$backup"
    echo "Backed up $dest"
  fi
  ln -s -- "$expected" "$dest"
  printf '%s\t%s\n' "$dest" "$src" >> "$manifest"
  echo "Linked $dest"
}

place_rendered() {
  local src="$1" dest="$2" rel backup
  mkdir -p -- "$(dirname -- "$dest")"
  if [[ -f "$dest" ]] && cmp -s "$dest" <(sed "s|@HOME@|$HOME_DIR|g" "$ROOT/$src"); then
    printf '%s\t@rendered:%s\n' "$dest" "$src" >> "$manifest"
    return
  fi
  if [[ -e "$dest" || -L "$dest" ]]; then
    rel="${dest#"$HOME_DIR"/}"
    backup="$backup_dir/$rel"
    mkdir -p -- "$(dirname -- "$backup")"
    mv -- "$dest" "$backup"
    echo "Backed up $dest"
  fi
  sed "s|@HOME@|$HOME_DIR|g" "$ROOT/$src" > "$dest"
  printf '%s\t@rendered:%s\n' "$dest" "$src" >> "$manifest"
  echo "Installed portable settings at $dest"
}

# Runtime state must be a per-user file, never a symlink into the Git checkout.
# Existing state is preserved; old managed symlinks are detached with their
# current contents before applications can write to them.
place_runtime_state() {
  local src="$1" dest="$2" expected target tmp
  expected="$ROOT/$src"
  mkdir -p -- "$(dirname -- "$dest")"

  if [[ -L "$dest" ]]; then
    target="$(readlink -f -- "$dest" 2>/dev/null || true)"
    if [[ "$target" == "$expected" ]]; then
      tmp="$(mktemp "${dest}.runtime.XXXXXX")"
      cp -L -- "$dest" "$tmp"
      mv -f -- "$tmp" "$dest"
      echo "Detached runtime state from repository: $dest"
    else
      echo "Preserved unrelated runtime-state symlink: $dest"
    fi
  elif [[ ! -e "$dest" ]]; then
    cp -- "$expected" "$dest"
    echo "Initialized runtime state: $dest"
  fi
}

while IFS= read -r -d '' file; do
  rel="${file#"$ROOT"/}"
  case "$rel" in
    config/qt5ct/qt5ct.conf|config/qt6ct/qt6ct.conf|config/jgmenu/prepend.csv|config/flameshot/flameshot.ini|config/autostart/com.abdownloadmanager.desktop|config/eww/Player/status/eq-status|config/eww/Player/status/ly-status|config/eww/Player/status/vz-status|config/eww/System-Menu/scripts/tips/tips-lock|config/polybar/scripts/tray-status) continue ;;
  esac
  place_link "$rel" "$HOME_DIR/.config/${rel#config/}"
done < <(find "$ROOT/config" -type f -print0 | sort -z)
place_rendered config/qt5ct/qt5ct.conf "$HOME_DIR/.config/qt5ct/qt5ct.conf"
place_rendered config/qt6ct/qt6ct.conf "$HOME_DIR/.config/qt6ct/qt6ct.conf"
place_rendered config/jgmenu/prepend.csv "$HOME_DIR/.config/jgmenu/prepend.csv"
place_rendered config/flameshot/flameshot.ini "$HOME_DIR/.config/flameshot/flameshot.ini"
place_rendered config/autostart/com.abdownloadmanager.desktop "$HOME_DIR/.config/autostart/com.abdownloadmanager.desktop"

place_runtime_state config/eww/Player/status/eq-status "$HOME_DIR/.config/eww/Player/status/eq-status"
place_runtime_state config/eww/Player/status/ly-status "$HOME_DIR/.config/eww/Player/status/ly-status"
place_runtime_state config/eww/Player/status/vz-status "$HOME_DIR/.config/eww/Player/status/vz-status"
place_runtime_state config/eww/System-Menu/scripts/tips/tips-lock "$HOME_DIR/.config/eww/System-Menu/scripts/tips/tips-lock"
place_runtime_state config/polybar/scripts/tray-status "$HOME_DIR/.config/polybar/scripts/tray-status"

while IFS= read -r -d '' file; do
  rel="${file#"$ROOT"/}"
  place_link "$rel" "$HOME_DIR/${rel#home/}"
done < <(find "$ROOT/home" -type f -print0 | sort -z)

place_link assets/plank/themes/Black "$HOME_DIR/.local/share/plank/themes/Black"
place_link assets/qylock/themes/clockwork/orbital "$HOME_DIR/.local/share/qylock/themes/clockwork/orbital"
place_link assets/quickshell-lockscreen "$HOME_DIR/.local/share/quickshell-lockscreen"
place_link themes/MR-Black "$HOME_DIR/.themes/MR-Black"
place_link icons/Bibata-Modern-Mono "$HOME_DIR/.local/share/icons/Bibata-Modern-Mono"
while IFS= read -r -d '' icon_dir; do
  rel="${icon_dir#"$ROOT/icons/Papirus-Dark-Dynamic-Light-e6c36c/"}"
  place_link "icons/Papirus-Dark-Dynamic-Light-e6c36c/$rel" "$HOME_DIR/.local/share/icons/Papirus-Dark/$rel"
done < <(find "$ROOT/icons/Papirus-Dark-Dynamic-Light-e6c36c" -mindepth 2 -maxdepth 2 -type d \( -name places -o -name mimetypes \) -print0 | sort -z)
while IFS= read -r -d '' app_dir; do
  rel="${app_dir#"$ROOT/"}"
  place_link "$rel" "$HOME_DIR/.local/share/icons/Papirus-Dark/${rel#icons/Papirus-Dark-Dynamic-Light-e6c36c/}"
done < <(find "$ROOT/icons/Papirus-Dark-Dynamic-Light-e6c36c" -mindepth 2 -maxdepth 2 -type l -name apps -print0 | sort -z)
place_link assets/MR-Black.colors "$HOME_DIR/.local/share/color-schemes/MR-Black.colors"
place_link assets/kde/syntax-highlighting/MR-Black.theme "$HOME_DIR/.local/share/org.kde.syntax-highlighting/themes/MR-Black.theme"
place_link assets/fonts/Poppins "$HOME_DIR/.local/share/fonts/MR-Desktop-Poppins"
place_link "assets/fonts/Big-John/BIG JOHN.otf" "$HOME_DIR/.local/share/fonts/BIG JOHN.otf"
for font in "$ROOT"/assets/fonts/icons/*.ttf; do
  [[ -e "$font" ]] || continue
  place_link "${font#"$ROOT"/}" "$HOME_DIR/.local/share/fonts/MR-Desktop-Icons/$(basename "$font")"
done

# Render Qt color-scheme path for this account (tracked source remains portable).
for qtconf in "$HOME_DIR/.config/qt5ct/qt5ct.conf" "$HOME_DIR/.config/qt6ct/qt6ct.conf"; do
  : # Rendered at install time by place_rendered below.
done
if command -v dconf >/dev/null; then
  if [[ ! -e "$STATE/dconf-plank.original.ini" ]]; then dconf dump /net/launchpad/plank/ > "$STATE/dconf-plank.original.ini" || true; fi
  dconf load /net/launchpad/plank/ < "$ROOT/assets/plank/dconf.ini" || echo "Could not apply Plank settings automatically."
fi
fc-cache -f "$HOME_DIR/.local/share/fonts" >/dev/null 2>&1 || true
if command -v fc-match >/dev/null && ! fc-match -f '%{family}' 'Sofia Pro' 2>/dev/null | grep -q 'Sofia Pro'; then
  echo "Sofia Pro is not installed. Add your licensed Sofia Pro font files to ~/.local/share/fonts and run fc-cache -f ~/.local/share/fonts to match the reference desktop."
fi
printf '%s\n' "$manifest" > "$latest"
echo
echo "Install complete. Sign out and select BSPWM in SDDM to start the session."
echo "Rollback with: bash \"$ROOT/install.sh\" --rollback"
echo "Existing configs and dconf snapshots remain in: $STATE/backups/$STAMP"
if [[ "$WITH_SDDM_ORBITAL" == 1 ]]; then bash "$ROOT/scripts/install-sddm-orbital.sh" --apply; fi
\t' read -r dest src; do
    [[ -n "${dest:-}" && -n "${src:-}" ]] || continue
    expected="$ROOT/$src"
    managed=0
    if [[ "$src" == @rendered:* ]]; then
      template="${src#@rendered:}"
      if [[ -f "$dest" ]] && cmp -s "$dest" <(sed "s|@HOME@|$HOME_DIR|g" "$ROOT/$template"); then managed=1; fi
    elif [[ -L "$dest" && "$(readlink -- "$dest")" == "$expected" ]]; then
      managed=1
    fi
    if [[ "$managed" == 1 ]]; then
      if [[ "${DRY_RUN:-0}" == 1 ]]; then echo "Would undo $dest"; continue; fi
      unlink -- "$dest"
      rel="${dest#"$HOME_DIR"/}"
      backup=""
      while IFS= read -r candidate; do
        if [[ -e "$candidate/$rel" || -L "$candidate/$rel" ]]; then backup="$candidate/$rel"; break; fi
      done < <(find "$STATE/backups" -mindepth 1 -maxdepth 1 -type d -print 2>/dev/null | sort -r)
      if [[ -n "$backup" ]]; then
        mkdir -p -- "$(dirname -- "$dest")"
        mv -- "$backup" "$dest"
        echo "Restored $dest"
      else
        echo "Removed managed entry $dest"
      fi
    else
      echo "Left unchanged (not the installed entry): $dest"
    fi
  done < "$manifest"
  if [[ -s "$STATE/dconf-plank.original.ini" ]] && command -v dconf >/dev/null; then
    dconf load /net/launchpad/plank/ < "$STATE/dconf-plank.original.ini" || echo "Could not restore Plank settings automatically."
  fi
  accent_backup="$STATE/backups/$stamp/gsettings-accent.original"
  if [[ -r "$accent_backup" ]] && command -v gsettings >/dev/null; then
    original_accent="$(<"$accent_backup")"
    if [[ "$original_accent" != __unset__ ]]; then
      original_accent="${original_accent#\'}"; original_accent="${original_accent%\'}"
      gsettings set org.gnome.desktop.interface accent-color "$original_accent" || echo "Could not restore GNOME accent color automatically."
    else
      gsettings reset org.gnome.desktop.interface accent-color || echo "Could not reset GNOME accent color automatically."
    fi
  fi
  sddm_marker="$STATE/backups/$stamp/sddm-orbital-backup-path"
  if [[ -r "$sddm_marker" && -r "$STATE/sddm-orbital/latest" ]]; then
    expected_sddm="$(<"$sddm_marker")"
    current_sddm="$(<"$STATE/sddm-orbital/latest")"
    if [[ -n "$expected_sddm" && "$current_sddm" == "$expected_sddm" ]]; then
      bash "$ROOT/scripts/install-sddm-orbital.sh" --rollback
    else
      echo "Left SDDM unchanged because its state changed after this install."
    fi
  fi
  echo "Rollback finished. Backups are retained."
  exit 0
fi

source "$ROOT/scripts/packages.sh"

if [[ "$MODE" == dry-run ]]; then
  printf 'Dry run. Repository: %s\n' "$ROOT"
  printf 'Would install %d CachyOS packages%s.\n' "${#packages[@]}" "$([[ $WITH_PACKAGES == 1 ]] && echo ' and AUR packages' || echo '')"
  printf 'Would back up conflicts and link %s configuration files/assets.\n' "$(find "$ROOT/config" "$ROOT/home" -type f | wc -l)"
  if [[ "$WITH_SDDM_ORBITAL" == 1 ]]; then printf 'Would preserve kernel, driver, boot, GRUB, EDID, and unrelated config; SDDM Orbital would be added with backup.\n'; else printf 'Would preserve kernel, driver, boot, GRUB, EDID, SDDM, and existing unrelated config.\n'; fi
  printf 'Apply with: bash "%s/install.sh" --apply [--no-orbital-sddm]\n' "$ROOT"
  exit 0
fi

[[ "$(uname -s)" == Linux && -x "$(command -v pacman || true)" ]] || { echo "This installer requires CachyOS/Arch Linux and pacman." >&2; exit 1; }
if [[ "$WITH_PACKAGES" == 1 ]]; then
  # This fork replaces stock bspwm; never let paru silently choose which one to remove.
  if [[ " ${packages[*]} " == *" bspwm "* && " ${aur_packages[*]} " == *" bspwm-rounded-corners-git "* ]]; then
    echo "Package conflict requires an owner decision: choose stock bspwm or bspwm-rounded-corners-git." >&2
    exit 1
  fi

  # Do not let one unavailable sync-repository name abort the complete transaction.
  sync_packages=()
  missing_sync_packages=()
  for package in "${packages[@]}"; do
    if pacman -Si -- "$package" >/dev/null 2>&1; then
      sync_packages+=("$package")
    else
      missing_sync_packages+=("$package")
    fi
  done

  if (( ${#missing_sync_packages[@]} )); then
    printf 'WARNING: unavailable from configured pacman repositories (skipped): %s\\n' "${missing_sync_packages[*]}" >&2
  fi
  if (( ${#sync_packages[@]} )); then
    sudo pacman -S --needed "${sync_packages[@]}"
  fi

  if ! command -v paru >/dev/null; then
    echo "paru is required to install AUR packages but is not available." >&2
    exit 1
  fi

  aur_available=()
  missing_aur_packages=()
  for package in "${aur_packages[@]}"; do
    if paru -Si -- "$package" >/dev/null 2>&1; then
      aur_available+=("$package")
    else
      missing_aur_packages+=("$package")
    fi
  done
  if (( ${#missing_aur_packages[@]} )); then
    printf 'WARNING: unavailable from configured repositories/AUR (skipped): %s\\n' "${missing_aur_packages[*]}" >&2
  fi

  if (( ${#aur_available[@]} )); then
    paru -S --needed "${aur_available[@]}"
  fi
fi

mkdir -p "$STATE/backups/$STAMP"
backup_dir="$STATE/backups/$STAMP"
manifest="$STATE/manifests/$STAMP.tsv"
mkdir -p "$(dirname "$manifest")"
: > "$manifest"
if command -v gsettings >/dev/null && gsettings list-keys org.gnome.desktop.interface 2>/dev/null | grep -qx accent-color; then
  gsettings get org.gnome.desktop.interface > "$backup_dir/gsettings-accent.original" || printf '__unset__\n' > "$backup_dir/gsettings-accent.original"
  gsettings set org.gnome.desktop.interface accent-color 'slate' || echo "Could not set the GNOME accent color to slate."
fi
printf '%s\n' "$manifest" > "$latest"

place_link() {
  local src="$1" dest="$2" expected rel backup
  expected="$ROOT/$src"
  if [[ -L "$dest" && "$(readlink -- "$dest")" == "$expected" ]]; then
    printf '%s\t%s\n' "$dest" "$src" >> "$manifest"
    return
  fi
  mkdir -p -- "$(dirname -- "$dest")"
  if [[ -e "$dest" || -L "$dest" ]]; then
    rel="${dest#"$HOME_DIR"/}"
    backup="$backup_dir/$rel"
    mkdir -p -- "$(dirname -- "$backup")"
    mv -- "$dest" "$backup"
    echo "Backed up $dest"
  fi
  ln -s -- "$expected" "$dest"
  printf '%s\t%s\n' "$dest" "$src" >> "$manifest"
  echo "Linked $dest"
}

place_rendered() {
  local src="$1" dest="$2" rel backup
  mkdir -p -- "$(dirname -- "$dest")"
  if [[ -f "$dest" ]] && cmp -s "$dest" <(sed "s|@HOME@|$HOME_DIR|g" "$ROOT/$src"); then
    printf '%s\t@rendered:%s\n' "$dest" "$src" >> "$manifest"
    return
  fi
  if [[ -e "$dest" || -L "$dest" ]]; then
    rel="${dest#"$HOME_DIR"/}"
    backup="$backup_dir/$rel"
    mkdir -p -- "$(dirname -- "$backup")"
    mv -- "$dest" "$backup"
    echo "Backed up $dest"
  fi
  sed "s|@HOME@|$HOME_DIR|g" "$ROOT/$src" > "$dest"
  printf '%s\t@rendered:%s\n' "$dest" "$src" >> "$manifest"
  echo "Installed portable settings at $dest"
}

# Runtime state must be a per-user file, never a symlink into the Git checkout.
# Existing state is preserved; old managed symlinks are detached with their
# current contents before applications can write to them.
place_runtime_state() {
  local src="$1" dest="$2" expected target tmp
  expected="$ROOT/$src"
  mkdir -p -- "$(dirname -- "$dest")"

  if [[ -L "$dest" ]]; then
    target="$(readlink -f -- "$dest" 2>/dev/null || true)"
    if [[ "$target" == "$expected" ]]; then
      tmp="$(mktemp "${dest}.runtime.XXXXXX")"
      cp -L -- "$dest" "$tmp"
      mv -f -- "$tmp" "$dest"
      echo "Detached runtime state from repository: $dest"
    else
      echo "Preserved unrelated runtime-state symlink: $dest"
    fi
  elif [[ ! -e "$dest" ]]; then
    cp -- "$expected" "$dest"
    echo "Initialized runtime state: $dest"
  fi
}

while IFS= read -r -d '' file; do
  rel="${file#"$ROOT"/}"
  case "$rel" in
    config/qt5ct/qt5ct.conf|config/qt6ct/qt6ct.conf|config/jgmenu/prepend.csv|config/flameshot/flameshot.ini|config/autostart/com.abdownloadmanager.desktop|config/eww/Player/status/eq-status|config/eww/Player/status/ly-status|config/eww/Player/status/vz-status|config/eww/System-Menu/scripts/tips/tips-lock|config/polybar/scripts/tray-status) continue ;;
  esac
  place_link "$rel" "$HOME_DIR/.config/${rel#config/}"
done < <(find "$ROOT/config" -type f -print0 | sort -z)
place_rendered config/qt5ct/qt5ct.conf "$HOME_DIR/.config/qt5ct/qt5ct.conf"
place_rendered config/qt6ct/qt6ct.conf "$HOME_DIR/.config/qt6ct/qt6ct.conf"
place_rendered config/jgmenu/prepend.csv "$HOME_DIR/.config/jgmenu/prepend.csv"
place_rendered config/flameshot/flameshot.ini "$HOME_DIR/.config/flameshot/flameshot.ini"
place_rendered config/autostart/com.abdownloadmanager.desktop "$HOME_DIR/.config/autostart/com.abdownloadmanager.desktop"

place_runtime_state config/eww/Player/status/eq-status "$HOME_DIR/.config/eww/Player/status/eq-status"
place_runtime_state config/eww/Player/status/ly-status "$HOME_DIR/.config/eww/Player/status/ly-status"
place_runtime_state config/eww/Player/status/vz-status "$HOME_DIR/.config/eww/Player/status/vz-status"
place_runtime_state config/eww/System-Menu/scripts/tips/tips-lock "$HOME_DIR/.config/eww/System-Menu/scripts/tips/tips-lock"
place_runtime_state config/polybar/scripts/tray-status "$HOME_DIR/.config/polybar/scripts/tray-status"

while IFS= read -r -d '' file; do
  rel="${file#"$ROOT"/}"
  place_link "$rel" "$HOME_DIR/${rel#home/}"
done < <(find "$ROOT/home" -type f -print0 | sort -z)

place_link assets/plank/themes/Black "$HOME_DIR/.local/share/plank/themes/Black"
place_link assets/qylock/themes/clockwork/orbital "$HOME_DIR/.local/share/qylock/themes/clockwork/orbital"
place_link assets/quickshell-lockscreen "$HOME_DIR/.local/share/quickshell-lockscreen"
place_link themes/MR-Black "$HOME_DIR/.themes/MR-Black"
place_link icons/Bibata-Modern-Mono "$HOME_DIR/.local/share/icons/Bibata-Modern-Mono"
while IFS= read -r -d '' icon_dir; do
  rel="${icon_dir#"$ROOT/icons/Papirus-Dark-Dynamic-Light-e6c36c/"}"
  place_link "icons/Papirus-Dark-Dynamic-Light-e6c36c/$rel" "$HOME_DIR/.local/share/icons/Papirus-Dark/$rel"
done < <(find "$ROOT/icons/Papirus-Dark-Dynamic-Light-e6c36c" -mindepth 2 -maxdepth 2 -type d \( -name places -o -name mimetypes \) -print0 | sort -z)
while IFS= read -r -d '' app_dir; do
  rel="${app_dir#"$ROOT/"}"
  place_link "$rel" "$HOME_DIR/.local/share/icons/Papirus-Dark/${rel#icons/Papirus-Dark-Dynamic-Light-e6c36c/}"
done < <(find "$ROOT/icons/Papirus-Dark-Dynamic-Light-e6c36c" -mindepth 2 -maxdepth 2 -type l -name apps -print0 | sort -z)
place_link assets/MR-Black.colors "$HOME_DIR/.local/share/color-schemes/MR-Black.colors"
place_link assets/kde/syntax-highlighting/MR-Black.theme "$HOME_DIR/.local/share/org.kde.syntax-highlighting/themes/MR-Black.theme"
place_link assets/fonts/Poppins "$HOME_DIR/.local/share/fonts/MR-Desktop-Poppins"
place_link "assets/fonts/Big-John/BIG JOHN.otf" "$HOME_DIR/.local/share/fonts/BIG JOHN.otf"
for font in "$ROOT"/assets/fonts/icons/*.ttf; do
  [[ -e "$font" ]] || continue
  place_link "${font#"$ROOT"/}" "$HOME_DIR/.local/share/fonts/MR-Desktop-Icons/$(basename "$font")"
done

# Render Qt color-scheme path for this account (tracked source remains portable).
for qtconf in "$HOME_DIR/.config/qt5ct/qt5ct.conf" "$HOME_DIR/.config/qt6ct/qt6ct.conf"; do
  : # Rendered at install time by place_rendered below.
done
if command -v dconf >/dev/null; then
  if [[ ! -e "$STATE/dconf-plank.original.ini" ]]; then dconf dump /net/launchpad/plank/ > "$STATE/dconf-plank.original.ini" || true; fi
  dconf load /net/launchpad/plank/ < "$ROOT/assets/plank/dconf.ini" || echo "Could not apply Plank settings automatically."
fi
fc-cache -f "$HOME_DIR/.local/share/fonts" >/dev/null 2>&1 || true
if command -v fc-match >/dev/null && ! fc-match -f '%{family}' 'Sofia Pro' 2>/dev/null | grep -q 'Sofia Pro'; then
  echo "Sofia Pro is not installed. Add your licensed Sofia Pro font files to ~/.local/share/fonts and run fc-cache -f ~/.local/share/fonts to match the reference desktop."
fi
printf '%s\n' "$manifest" > "$latest"
echo
echo "Install complete. Sign out and select BSPWM in SDDM to start the session."
echo "Rollback with: bash \"$ROOT/install.sh\" --rollback"
echo "Existing configs and dconf snapshots remain in: $STATE/backups/$STAMP"
if [[ "$WITH_SDDM_ORBITAL" == 1 ]]; then
  sddm_latest="$STATE/sddm-orbital/latest"
  sddm_before=""
  [[ -r "$sddm_latest" ]] && sddm_before="$(<"$sddm_latest")"
  bash "$ROOT/scripts/install-sddm-orbital.sh" --apply
  sddm_after=""
  [[ -r "$sddm_latest" ]] && sddm_after="$(<"$sddm_latest")"
  if [[ -n "$sddm_after" && "$sddm_after" != "$sddm_before" ]]; then
    printf '%s\\n' "$sddm_after" > "$backup_dir/sddm-orbital-backup-path"
  fi
fi
\t' read -r dest src; do
    [[ -n "${dest:-}" && -n "${src:-}" ]] || continue
    expected="$ROOT/$src"
    managed=0
    if [[ "$src" == @rendered:* ]]; then
      template="${src#@rendered:}"
      if [[ -f "$dest" ]] && cmp -s "$dest" <(sed "s|@HOME@|$HOME_DIR|g" "$ROOT/$template"); then managed=1; fi
    elif [[ -L "$dest" && "$(readlink -- "$dest")" == "$expected" ]]; then
      managed=1
    fi
    if [[ "$managed" == 1 ]]; then
      if [[ "${DRY_RUN:-0}" == 1 ]]; then echo "Would undo $dest"; continue; fi
      unlink -- "$dest"
      rel="${dest#"$HOME_DIR"/}"
      backup=""
      while IFS= read -r candidate; do
        if [[ -e "$candidate/$rel" || -L "$candidate/$rel" ]]; then backup="$candidate/$rel"; break; fi
      done < <(find "$STATE/backups" -mindepth 1 -maxdepth 1 -type d -print 2>/dev/null | sort -r)
      if [[ -n "$backup" ]]; then
        mkdir -p -- "$(dirname -- "$dest")"
        mv -- "$backup" "$dest"
        echo "Restored $dest"
      else
        echo "Removed managed entry $dest"
      fi
    else
      echo "Left unchanged (not the installed entry): $dest"
    fi
  done < "$manifest"
  if [[ -s "$STATE/dconf-plank.original.ini" ]] && command -v dconf >/dev/null; then
    dconf load /net/launchpad/plank/ < "$STATE/dconf-plank.original.ini" || echo "Could not restore Plank settings automatically."
  fi
  stamp="$(basename "$manifest" .tsv)"
  accent_backup="$STATE/backups/$stamp/gsettings-accent.original"
  if [[ -r "$accent_backup" ]] && command -v gsettings >/dev/null; then
    original_accent="$(<"$accent_backup")"
    if [[ "$original_accent" != __unset__ ]]; then
      original_accent="${original_accent#\'}"; original_accent="${original_accent%\'}"
      gsettings set org.gnome.desktop.interface accent-color "$original_accent" || echo "Could not restore GNOME accent color automatically."
    else
      gsettings reset org.gnome.desktop.interface accent-color || echo "Could not reset GNOME accent color automatically."
    fi
  fi
  if [[ -r "$STATE/sddm-orbital/latest" ]]; then bash "$ROOT/scripts/install-sddm-orbital.sh" --rollback; fi
  echo "Rollback finished. Backups are retained."
  exit 0
fi

source "$ROOT/scripts/packages.sh"

if [[ "$MODE" == dry-run ]]; then
  printf 'Dry run. Repository: %s\n' "$ROOT"
  printf 'Would install %d CachyOS packages%s.\n' "${#packages[@]}" "$([[ $WITH_PACKAGES == 1 ]] && echo ' and AUR packages' || echo '')"
  printf 'Would back up conflicts and link %s configuration files/assets.\n' "$(find "$ROOT/config" "$ROOT/home" -type f | wc -l)"
  if [[ "$WITH_SDDM_ORBITAL" == 1 ]]; then printf 'Would preserve kernel, driver, boot, GRUB, EDID, and unrelated config; SDDM Orbital would be added with backup.\n'; else printf 'Would preserve kernel, driver, boot, GRUB, EDID, SDDM, and existing unrelated config.\n'; fi
  printf 'Apply with: bash "%s/install.sh" --apply [--no-orbital-sddm]\n' "$ROOT"
  exit 0
fi

[[ "$(uname -s)" == Linux && -x "$(command -v pacman || true)" ]] || { echo "This installer requires CachyOS/Arch Linux and pacman." >&2; exit 1; }
if [[ "$WITH_PACKAGES" == 1 ]]; then
  # This fork replaces stock bspwm; never let paru silently choose which one to remove.
  if [[ " ${packages[*]} " == *" bspwm "* && " ${aur_packages[*]} " == *" bspwm-rounded-corners-git "* ]]; then
    echo "Package conflict requires an owner decision: choose stock bspwm or bspwm-rounded-corners-git." >&2
    exit 1
  fi

  # Do not let one unavailable sync-repository name abort the complete transaction.
  sync_packages=()
  missing_sync_packages=()
  for package in "${packages[@]}"; do
    if pacman -Si -- "$package" >/dev/null 2>&1; then
      sync_packages+=("$package")
    else
      missing_sync_packages+=("$package")
    fi
  done

  if (( ${#missing_sync_packages[@]} )); then
    printf 'WARNING: unavailable from configured pacman repositories (skipped): %s\\n' "${missing_sync_packages[*]}" >&2
  fi
  if (( ${#sync_packages[@]} )); then
    sudo pacman -S --needed "${sync_packages[@]}"
  fi

  if ! command -v paru >/dev/null; then
    echo "paru is required to install AUR packages but is not available." >&2
    exit 1
  fi

  aur_available=()
  missing_aur_packages=()
  for package in "${aur_packages[@]}"; do
    if paru -Si -- "$package" >/dev/null 2>&1; then
      aur_available+=("$package")
    else
      missing_aur_packages+=("$package")
    fi
  done
  if (( ${#missing_aur_packages[@]} )); then
    printf 'WARNING: unavailable from configured repositories/AUR (skipped): %s\\n' "${missing_aur_packages[*]}" >&2
  fi

  if (( ${#aur_available[@]} )); then
    paru -S --needed "${aur_available[@]}"
  fi
fi

mkdir -p "$STATE/backups/$STAMP"
backup_dir="$STATE/backups/$STAMP"
manifest="$STATE/manifests/$STAMP.tsv"
mkdir -p "$(dirname "$manifest")"
: > "$manifest"
if command -v gsettings >/dev/null && gsettings list-keys org.gnome.desktop.interface 2>/dev/null | grep -qx accent-color; then
  gsettings get org.gnome.desktop.interface > "$backup_dir/gsettings-accent.original" || printf '__unset__\n' > "$backup_dir/gsettings-accent.original"
  gsettings set org.gnome.desktop.interface accent-color 'slate' || echo "Could not set the GNOME accent color to slate."
fi
printf '%s\n' "$manifest" > "$latest"

place_link() {
  local src="$1" dest="$2" expected rel backup
  expected="$ROOT/$src"
  if [[ -L "$dest" && "$(readlink -- "$dest")" == "$expected" ]]; then
    printf '%s\t%s\n' "$dest" "$src" >> "$manifest"
    return
  fi
  mkdir -p -- "$(dirname -- "$dest")"
  if [[ -e "$dest" || -L "$dest" ]]; then
    rel="${dest#"$HOME_DIR"/}"
    backup="$backup_dir/$rel"
    mkdir -p -- "$(dirname -- "$backup")"
    mv -- "$dest" "$backup"
    echo "Backed up $dest"
  fi
  ln -s -- "$expected" "$dest"
  printf '%s\t%s\n' "$dest" "$src" >> "$manifest"
  echo "Linked $dest"
}

place_rendered() {
  local src="$1" dest="$2" rel backup
  mkdir -p -- "$(dirname -- "$dest")"
  if [[ -f "$dest" ]] && cmp -s "$dest" <(sed "s|@HOME@|$HOME_DIR|g" "$ROOT/$src"); then
    printf '%s\t@rendered:%s\n' "$dest" "$src" >> "$manifest"
    return
  fi
  if [[ -e "$dest" || -L "$dest" ]]; then
    rel="${dest#"$HOME_DIR"/}"
    backup="$backup_dir/$rel"
    mkdir -p -- "$(dirname -- "$backup")"
    mv -- "$dest" "$backup"
    echo "Backed up $dest"
  fi
  sed "s|@HOME@|$HOME_DIR|g" "$ROOT/$src" > "$dest"
  printf '%s\t@rendered:%s\n' "$dest" "$src" >> "$manifest"
  echo "Installed portable settings at $dest"
}

# Runtime state must be a per-user file, never a symlink into the Git checkout.
# Existing state is preserved; old managed symlinks are detached with their
# current contents before applications can write to them.
place_runtime_state() {
  local src="$1" dest="$2" expected target tmp
  expected="$ROOT/$src"
  mkdir -p -- "$(dirname -- "$dest")"

  if [[ -L "$dest" ]]; then
    target="$(readlink -f -- "$dest" 2>/dev/null || true)"
    if [[ "$target" == "$expected" ]]; then
      tmp="$(mktemp "${dest}.runtime.XXXXXX")"
      cp -L -- "$dest" "$tmp"
      mv -f -- "$tmp" "$dest"
      echo "Detached runtime state from repository: $dest"
    else
      echo "Preserved unrelated runtime-state symlink: $dest"
    fi
  elif [[ ! -e "$dest" ]]; then
    cp -- "$expected" "$dest"
    echo "Initialized runtime state: $dest"
  fi
}

while IFS= read -r -d '' file; do
  rel="${file#"$ROOT"/}"
  case "$rel" in
    config/qt5ct/qt5ct.conf|config/qt6ct/qt6ct.conf|config/jgmenu/prepend.csv|config/flameshot/flameshot.ini|config/autostart/com.abdownloadmanager.desktop|config/eww/Player/status/eq-status|config/eww/Player/status/ly-status|config/eww/Player/status/vz-status|config/eww/System-Menu/scripts/tips/tips-lock|config/polybar/scripts/tray-status) continue ;;
  esac
  place_link "$rel" "$HOME_DIR/.config/${rel#config/}"
done < <(find "$ROOT/config" -type f -print0 | sort -z)
place_rendered config/qt5ct/qt5ct.conf "$HOME_DIR/.config/qt5ct/qt5ct.conf"
place_rendered config/qt6ct/qt6ct.conf "$HOME_DIR/.config/qt6ct/qt6ct.conf"
place_rendered config/jgmenu/prepend.csv "$HOME_DIR/.config/jgmenu/prepend.csv"
place_rendered config/flameshot/flameshot.ini "$HOME_DIR/.config/flameshot/flameshot.ini"
place_rendered config/autostart/com.abdownloadmanager.desktop "$HOME_DIR/.config/autostart/com.abdownloadmanager.desktop"

place_runtime_state config/eww/Player/status/eq-status "$HOME_DIR/.config/eww/Player/status/eq-status"
place_runtime_state config/eww/Player/status/ly-status "$HOME_DIR/.config/eww/Player/status/ly-status"
place_runtime_state config/eww/Player/status/vz-status "$HOME_DIR/.config/eww/Player/status/vz-status"
place_runtime_state config/eww/System-Menu/scripts/tips/tips-lock "$HOME_DIR/.config/eww/System-Menu/scripts/tips/tips-lock"
place_runtime_state config/polybar/scripts/tray-status "$HOME_DIR/.config/polybar/scripts/tray-status"

while IFS= read -r -d '' file; do
  rel="${file#"$ROOT"/}"
  place_link "$rel" "$HOME_DIR/${rel#home/}"
done < <(find "$ROOT/home" -type f -print0 | sort -z)

place_link assets/plank/themes/Black "$HOME_DIR/.local/share/plank/themes/Black"
place_link assets/qylock/themes/clockwork/orbital "$HOME_DIR/.local/share/qylock/themes/clockwork/orbital"
place_link assets/quickshell-lockscreen "$HOME_DIR/.local/share/quickshell-lockscreen"
place_link themes/MR-Black "$HOME_DIR/.themes/MR-Black"
place_link icons/Bibata-Modern-Mono "$HOME_DIR/.local/share/icons/Bibata-Modern-Mono"
while IFS= read -r -d '' icon_dir; do
  rel="${icon_dir#"$ROOT/icons/Papirus-Dark-Dynamic-Light-e6c36c/"}"
  place_link "icons/Papirus-Dark-Dynamic-Light-e6c36c/$rel" "$HOME_DIR/.local/share/icons/Papirus-Dark/$rel"
done < <(find "$ROOT/icons/Papirus-Dark-Dynamic-Light-e6c36c" -mindepth 2 -maxdepth 2 -type d \( -name places -o -name mimetypes \) -print0 | sort -z)
while IFS= read -r -d '' app_dir; do
  rel="${app_dir#"$ROOT/"}"
  place_link "$rel" "$HOME_DIR/.local/share/icons/Papirus-Dark/${rel#icons/Papirus-Dark-Dynamic-Light-e6c36c/}"
done < <(find "$ROOT/icons/Papirus-Dark-Dynamic-Light-e6c36c" -mindepth 2 -maxdepth 2 -type l -name apps -print0 | sort -z)
place_link assets/MR-Black.colors "$HOME_DIR/.local/share/color-schemes/MR-Black.colors"
place_link assets/kde/syntax-highlighting/MR-Black.theme "$HOME_DIR/.local/share/org.kde.syntax-highlighting/themes/MR-Black.theme"
place_link assets/fonts/Poppins "$HOME_DIR/.local/share/fonts/MR-Desktop-Poppins"
place_link "assets/fonts/Big-John/BIG JOHN.otf" "$HOME_DIR/.local/share/fonts/BIG JOHN.otf"
for font in "$ROOT"/assets/fonts/icons/*.ttf; do
  [[ -e "$font" ]] || continue
  place_link "${font#"$ROOT"/}" "$HOME_DIR/.local/share/fonts/MR-Desktop-Icons/$(basename "$font")"
done

# Render Qt color-scheme path for this account (tracked source remains portable).
for qtconf in "$HOME_DIR/.config/qt5ct/qt5ct.conf" "$HOME_DIR/.config/qt6ct/qt6ct.conf"; do
  : # Rendered at install time by place_rendered below.
done
if command -v dconf >/dev/null; then
  if [[ ! -e "$STATE/dconf-plank.original.ini" ]]; then dconf dump /net/launchpad/plank/ > "$STATE/dconf-plank.original.ini" || true; fi
  dconf load /net/launchpad/plank/ < "$ROOT/assets/plank/dconf.ini" || echo "Could not apply Plank settings automatically."
fi
fc-cache -f "$HOME_DIR/.local/share/fonts" >/dev/null 2>&1 || true
if command -v fc-match >/dev/null && ! fc-match -f '%{family}' 'Sofia Pro' 2>/dev/null | grep -q 'Sofia Pro'; then
  echo "Sofia Pro is not installed. Add your licensed Sofia Pro font files to ~/.local/share/fonts and run fc-cache -f ~/.local/share/fonts to match the reference desktop."
fi
printf '%s\n' "$manifest" > "$latest"
echo
echo "Install complete. Sign out and select BSPWM in SDDM to start the session."
echo "Rollback with: bash \"$ROOT/install.sh\" --rollback"
echo "Existing configs and dconf snapshots remain in: $STATE/backups/$STAMP"
if [[ "$WITH_SDDM_ORBITAL" == 1 ]]; then bash "$ROOT/scripts/install-sddm-orbital.sh" --apply; fi
