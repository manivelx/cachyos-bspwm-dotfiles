#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home"
mkdir -p -- "$HOME" "$tmp/bin"

cat > "$tmp/bin/pacman" <<'STUB'
#!/usr/bin/env sh
exit 0
STUB
cat > "$tmp/bin/dconf" <<'STUB'
#!/usr/bin/env sh
exit 0
STUB
cat > "$tmp/bin/gsettings" <<'STUB'
#!/usr/bin/env sh
exit 0
STUB
cat > "$tmp/bin/fc-cache" <<'STUB'
#!/usr/bin/env sh
exit 0
STUB
cat > "$tmp/bin/fc-match" <<'STUB'
#!/usr/bin/env sh
printf 'Sofia Pro'
STUB
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"

status_paths=(
  ".config/eww/Player/status/eq-status"
  ".config/eww/Player/status/ly-status"
  ".config/eww/Player/status/vz-status"
  ".config/eww/System-Menu/scripts/tips/tips-lock"
  ".config/polybar/scripts/tray-status"
)
source_paths=(
  "config/eww/Player/status/eq-status"
  "config/eww/Player/status/ly-status"
  "config/eww/Player/status/vz-status"
  "config/eww/System-Menu/scripts/tips/tips-lock"
  "config/polybar/scripts/tray-status"
)

for i in "${!source_paths[@]}"; do
  cp -- "$ROOT/${source_paths[$i]}" "$tmp/source-$i"
done

# A matching rendered config that predates this install must survive rollback.
rendered_dest="$HOME/.config/qt5ct/qt5ct.conf"
mkdir -p -- "$(dirname -- "$rendered_dest")"
sed "s|@HOME@|$HOME|g" "$ROOT/config/qt5ct/qt5ct.conf" > "$rendered_dest"
cp -- "$rendered_dest" "$tmp/preexisting-qt5ct.conf"

# A matching symlink that predates this install must survive its rollback.
preexisting_link="$HOME/.config/bspwm/bspwmrc"
mkdir -p -- "$(dirname -- "$preexisting_link")"
ln -s -- "$ROOT/config/bspwm/bspwmrc" "$preexisting_link"

# Simulate an existing checkout-managed symlink from an earlier installer version.
mkdir -p -- "$HOME/.config/eww/Player/status"
ln -s -- "$ROOT/config/eww/Player/status/eq-status" "$HOME/.config/eww/Player/status/eq-status"

bash "$ROOT/install.sh" --apply --no-packages --no-orbital-sddm >/dev/null

for path in "${status_paths[@]}"; do
  dest="$HOME/$path"
  [[ -f "$dest" && ! -L "$dest" ]] || {
    printf 'FAIL: runtime state was not installed as a regular per-user file: %s\n' "$dest" >&2
    exit 1
  }
done
initial_values=("Off" "Off" "Off" "off" "")
for i in "${!status_paths[@]}"; do
  [[ "$(<"$HOME/${status_paths[$i]}")" == "${initial_values[$i]}" ]] || {
    printf 'FAIL: incorrect initial runtime state for %s.\n' "${status_paths[$i]}" >&2
    exit 1
  }
done
printf 'PASS: mutable desktop state is installed as per-user regular files with correct defaults.\n'

printf 'Off\n' > "$HOME/${status_paths[0]}"
printf 'On\n' > "$HOME/${status_paths[1]}"
printf 'On\n' > "$HOME/${status_paths[2]}"
printf 'custom\n' > "$HOME/${status_paths[3]}"
printf '\n' > "$HOME/${status_paths[4]}"

sleep 1
bash "$ROOT/install.sh" --apply --no-packages --no-orbital-sddm >/dev/null

expected_values=("Off" "On" "On" "custom" "")
for i in "${!status_paths[@]}"; do
  actual="$(<"$HOME/${status_paths[$i]}")"
  [[ "$actual" == "${expected_values[$i]}" ]] || {
    printf 'FAIL: re-install overwrote runtime state %s (got %s).\n' "${status_paths[$i]}" "$actual" >&2
    exit 1
  }
  cmp -s "$ROOT/${source_paths[$i]}" "$tmp/source-$i" || {
    printf 'FAIL: installer modified tracked runtime-state source %s.\n' "${source_paths[$i]}" >&2
    exit 1
  }
done
printf 'PASS: re-install preserves runtime state and leaves tracked defaults unchanged.\n'

bash "$ROOT/install.sh" --rollback >/dev/null
cmp -s "$rendered_dest" "$tmp/preexisting-qt5ct.conf" || {
  printf 'FAIL: rollback removed or changed a pre-existing matching rendered config.\n' >&2
  exit 1
}
[[ -L "$preexisting_link" && "$(readlink -- "$preexisting_link")" == "$ROOT/config/bspwm/bspwmrc" ]] || {
  printf 'FAIL: rollback removed or changed a pre-existing matching symlink.\n' >&2
  exit 1
}
for i in "${!status_paths[@]}"; do
  [[ -f "$HOME/${status_paths[$i]}" && "$(<"$HOME/${status_paths[$i]}")" == "${expected_values[$i]}" ]] || {
    printf 'FAIL: rollback removed or changed runtime state %s.\n' "${status_paths[$i]}" >&2
    exit 1
  }
done
printf 'PASS: rollback leaves per-user runtime state intact.\n'
