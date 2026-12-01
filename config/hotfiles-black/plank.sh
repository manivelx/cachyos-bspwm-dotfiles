#!/bin/sh
# Applies the dock settings (macOS-style zoom). Safe to re-run.
command -v dconf >/dev/null 2>&1 || exit 0
B=/net/launchpad/plank/docks/dock1
dconf write $B/theme "'Black'"
dconf write $B/icon-size 32
dconf write $B/zoom-enabled true
dconf write $B/zoom-percent 160
dconf write $B/position "'bottom'"
dconf write $B/alignment "'center'"
dconf write $B/hide-mode "'window-dodge'"
dconf write $B/unhide-delay 120
dconf write $B/hide-delay 250
dconf write $B/pressure-reveal false
dconf write $B/lock-items false
dconf write $B/show-dock-item false
