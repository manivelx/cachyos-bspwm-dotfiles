<p align="center">
  <img src="./readme-banner.svg" alt="CachyOS · BSPWM Desktop — X11 TILING · EWW DASHBOARD · POLYBAR · ORBITAL LOCK" width="100%" />
</p>

<p align="center"><strong>curated CachyOS/X11 desktop setup based on BSPWM, SXHKD, Polybar, Eww, Picom, Rofi, Dunst, and Plank. The visual palette is black, white, and gold. It includes the dashboard and system centre, five workspaces, app shortcuts, a transparent Plank theme with zoom, clipboard history, GTK/Qt/KDE preferences, Thunar settings, terminal defaults, Fastfetch, and the Orbital lock/login assets. It also installs the current desktop apps and utilities used by this configuration, including ChatGPT Desktop, Mullvad Browser, AB Download Manager, MPV, VLC, and Visual Studio Code.</strong></p>

<p align="center">
  <img src="https://img.shields.io/badge/DISTRO-CACHYOS-D4AF37?style=for-the-badge&labelColor=171717" alt="DISTRO: CACHYOS" />
  <img src="https://img.shields.io/badge/WINDOW_MANAGER-BSPWM___X11-F4E8C1?style=for-the-badge&labelColor=171717" alt="WINDOW MANAGER: BSPWM · X11" />
  <img src="https://img.shields.io/badge/DESKTOP_UI-POLYBAR___EWW-55B8A6?style=for-the-badge&labelColor=171717" alt="DESKTOP UI: POLYBAR · EWW" />
</p>

<p align="center">
  <a href="https://github.com/manivelx/cachyos-bspwm-dotfiles"><img src="https://img.shields.io/badge/GITHUB-SOURCE-181717?style=for-the-badge&logo=github&logoColor=white" alt="GitHub repository" /></a> &nbsp; <a href="https://manivelx.github.io"><img src="https://img.shields.io/badge/PORTFOLIO-MANIVELX.GITHUB.IO-EC4899?style=for-the-badge" alt="Portfolio website" /></a> &nbsp; <a href="https://www.linkedin.com/in/mr-manivel-r/"><img src="https://img.shields.io/badge/LINKEDIN-PROFILE-0A66C2?style=for-the-badge&logo=linkedin&logoColor=white" alt="LinkedIn profile" /></a>
</p>

---

<h2 align="center">• install •</h2>
<hr />

From a fresh CachyOS install with a working network connection and an account with `sudo` access, a single command downloads and runs the installer:

```bash
curl -fsSL https://raw.githubusercontent.com/manivelx/cachyos-bspwm-dotfiles/main/bootstrap.sh | bash -s -- --apply
```

The bootstrap keeps a full local checkout at `~/.local/share/cachyos-bspwm-dotfiles`, so rollback remains available. To review the dry run first, omit `--apply`; then run the saved `install.sh --apply`. The package step installs CachyOS packages with `pacman` and desktop/AUR packages with `paru`. It includes the Python modules used by the lyrics widget (`python-requests` and `python-pytz`). Review package prompts before accepting, then select **BSPWM** at the login screen. It installs the desktop stack and listed desktop apps, not every unrelated package from the source machine.

By default, apply backs up a conflicting managed SDDM drop-in, installs the bundled Orbital theme only if no Orbital theme already exists, and selects it for SDDM. It does not restart SDDM, so the change takes effect at the next login screen. Use `--no-orbital-sddm` to keep SDDM unchanged. Undo with `bash install.sh --rollback`.

To apply configs without packages or SDDM changes: `bash install.sh --apply --no-packages --no-orbital-sddm`.

<h2 align="center">• orbital screen lock •</h2>
<hr />

The repo includes the Orbital Quickshell lock and Orbital SDDM theme. `Super+L` starts the Orbital lock on the configured BSPWM/X11 session, with XSecureLock as a fallback if Orbital fails to start. The lock script hides the panel and dock while locked and restores them on exit. The Orbital SDDM login theme is selected by default during install. If a lock session hangs, switch to a TTY with `Ctrl+Alt+F3` and run `pkill -f lock_shell.qml; ~/.local/bin/mr-lock-restore`.

<h2 align="center">• screenshots •</h2>
<hr />

![Desktop](docs/screenshots/desktop.png)

![Application launcher](docs/screenshots/launcher.png)

![Clipboard history](docs/screenshots/clipboard.png)

![System centre](docs/screenshots/system-centre.png)

<h2 align="center">• colour rules •</h2>
<hr />

- Top bar, selection, and highlight are pure white.
- Gold is reserved for icons, logos, and folders; it is never used for selection.
- The remaining desktop surfaces use black.

<h2 align="center">• undo user configuration •</h2>
<hr />

```bash
bash ~/.local/share/cachyos-bspwm-dotfiles/install.sh --rollback
```

The installer stores replaced files and the original Plank settings in `~/.local/state/cachyos-bspwm-dotfiles/`. Rollback restores those files and removes only symlinks that still point into this repository. Package installation is not undone; remove packages separately if you choose. Backups are intentionally retained.

<h2 align="center">• personal setup •</h2>
<hr />

- The dashboard weather config is prefilled for Tiruchirappalli. Edit `~/.config/eww/weather.conf` to use another city; Open-Meteo needs no API key.
- Add an optional wallpaper at `~/.wallpapers/wall.png` (or `.jpg`/`.jpeg`). Without one, BSPWM uses a black background.
- For gold Papirus folders, after installation run `sudo papirus-folders -C yellow --theme Papirus-Dark`. It changes the installed icons in `/usr/share/icons` and is not run automatically. Restore stock folders with `sudo papirus-folders -C default --theme Papirus-Dark`.
- The GTK theme is `MR-Black`; Qt uses its matching `MR-Black` scheme. Papirus-Dark and the bundled Bibata cursor are used for icons and cursor.
- The Micro editor uses the included `MR-Black` scheme. VLC selects its dark palette.
- Big John is bundled from its author's shareable, free personal and commercial release. Sofia Pro is detected if already installed; the installer does not bundle it because its desktop license prohibits distributing the font file. To reproduce the reference typography, install your licensed Sofia Pro files into `~/.local/share/fonts/` before or after setup, then run `fc-cache -f ~/.local/share/fonts`.

<h2 align="center">• what the installer leaves alone •</h2>
<hr />

It does not edit GRUB, the kernel, NVIDIA drivers, EDID/display profiles, unrelated system services, or unrelated user settings. SDDM is changed only as needed to select Orbital; `--no-orbital-sddm` skips this. It does not delete logs, caches, backups, or other files. Config files are linked individually so unrelated files in the same config directories remain in place.

<h2 align="center">• portability and redistribution •</h2>
<hr />

The repository excludes machine-specific display settings, personal bookmarks, browser/application profiles, clipboard data, histories, logs, and wallpaper files. It exports only the desktop configuration files needed by this setup, not the home folder wholesale. Sofia Pro is not bundled because its license does not allow redistribution; keep a separately licensed copy in `~/.local/share/fonts/` for the same typography. Big John is included with attribution and the author's stated free-use terms. License texts are included for Poppins, Outfit, Feather, Material Design Icons, Bibata, and Qylock. The local MR-Black theme and MR glyph fonts came from the existing desktop and still need an explicit redistribution/license decision before publishing. No repository-wide license is asserted here.

Panel geometry is tuned for the source setup's 1920×1080 display and may need adjustment at other resolutions.
