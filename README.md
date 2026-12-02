<h1 align="center">CachyOS / BSPWM</h1>
<p align="center"><strong>A reproducible X11 desktop, from install to rollback.</strong></p>
<p align="center">
  <img src="https://img.shields.io/badge/CachyOS-LINUX-D6BD78?style=for-the-badge&labelColor=20232a&logo=archlinux&logoColor=white" alt="CachyOS" />
  <img src="https://img.shields.io/badge/BSPWM-WINDOW_MANAGER-55B8A6?style=for-the-badge&labelColor=20232a" alt="BSPWM" />
  <img src="https://img.shields.io/badge/Polybar-PANEL-D8C58A?style=for-the-badge&labelColor=20232a" alt="Polybar" />
  <img src="https://img.shields.io/badge/Eww-WIDGETS-65B8A5?style=for-the-badge&labelColor=20232a" alt="Eww" />
  <img src="https://img.shields.io/badge/Picom-COMPOSITOR-8C91D6?style=for-the-badge&labelColor=20232a" alt="Picom" />
</p>

A reproducible CachyOS desktop configuration centred on BSPWM and SXHKD, with Polybar, Eww, Picom, Rofi, Dunst, Plank and Orbital lock/login assets. It includes an installer, backups and rollback.
## Install

From a fresh CachyOS installation with network access and a sudo-enabled user:

```bash
curl -fsSL https://raw.githubusercontent.com/manivelx/cachyos-bspwm-dotfiles/main/bootstrap.sh | bash -s -- --apply
```

The bootstrap retains a checkout at `~/.local/share/cachyos-bspwm-dotfiles`. For a review-first install, run the bootstrap without `--apply`, inspect the saved installer, then execute `install.sh --apply`.

The package step uses `pacman` and `paru`. Review package prompts before accepting them, then select BSPWM at the login screen.

To apply configuration without package installation or SDDM changes:

```bash
bash install.sh --apply --no-packages --no-orbital-sddm
```

## Orbital login and lock

The repository includes the Orbital Quickshell lock and Orbital SDDM theme. `Super+L` starts the lock in the configured BSPWM/X11 session; XSecureLock is the fallback if Orbital fails. The lock script hides the panel and dock while locked and restores them on exit.

By default, installation selects the bundled Orbital SDDM theme but does not restart SDDM. Use `--no-orbital-sddm` to leave SDDM unchanged.

If a lock session hangs, switch to a TTY and run:

```bash
pkill -f lock_shell.qml
~/.local/bin/mr-lock-restore
```

## Keep awake and dock switch

- `Super+Shift+A` (or `mr-awake toggle`) keeps the screen on and blocks suspend. The icon at the left of the right-hand Polybar group shows the state (white ○ = off, gold ● awake = on); turning it off restores the normal screen timers. Terminal: `mr-awake on|off|toggle|status`.
- The Plank dock can be switched off to save about 200 MB of RAM: `mr-dock off` (stays off after a reboot), `mr-dock on` to bring it back. The state is the flag file `~/.config/mr-dock/off`, which is not tracked.
- Dashboard, system centre and floating settings windows close when you click outside them (`mr-clickaway`).

## Visual reference

![Desktop](docs/screenshots/desktop.png)

![Application launcher](docs/screenshots/launcher.png)

![Clipboard history](docs/screenshots/clipboard.png)

![System centre](docs/screenshots/system-centre.png)

## Palette and layout

- Black is the base surface.
- White is used for the top bar, selection and highlights.
- Gold is reserved for icons, logos and folders; never for selection or highlights.
- Folder icons use a Windows-Explorer-like style in gold and white; file icons are white, gold or black. There is no blue.

The setup includes five workspaces, a dashboard and system centre, application shortcuts, clipboard history, GTK/Qt/KDE preferences, Thunar settings, terminal defaults and Fastfetch.

## Rollback

```bash
bash ~/.local/share/cachyos-bspwm-dotfiles/install.sh --rollback
```

Rollback restores replaced files and removes only symlinks that still point into this repository. Package installation is not reversed. Backups are intentionally retained.

## Personalisation

- The Eww weather configuration defaults to Tiruchirappalli. Edit `~/.config/eww/weather.conf` to change the city.
- An optional wallpaper can be placed at `~/.wallpapers/wall.png` (or JPG/JPEG).
- Sofia Pro is detected if already installed but is not bundled because its desktop licence prohibits redistribution.
- The installer does not edit GRUB, kernel settings, NVIDIA drivers, EDID/display profiles or unrelated services.

Panel geometry is tuned for a 1920×1080 display and may need adjustment at other resolutions. Review the installer and its options before applying changes.
