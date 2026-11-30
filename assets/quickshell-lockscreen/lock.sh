#!/usr/bin/env bash
# Restored Ryoku/Qylock Orbital wrapper. X11 uses its fullscreen fallback;
# if Quickshell is unavailable, return control to the existing XSecureLock.
DIR="$HOME/.local/share/quickshell-lockscreen"
command -v quickshell >/dev/null 2>&1 || { echo "qylock: quickshell is not installed; using the configured X11 fallback" >&2; exit 127; }
export QML2_IMPORT_PATH="$DIR/imports:${QML2_IMPORT_PATH:-}"
export QML_XHR_ALLOW_FILE_READ=1
if [ -z "${XDG_SESSION_TYPE:-}" ]; then
  sid="${XDG_SESSION_ID:-$(loginctl list-sessions --no-legend 2>/dev/null | awk -v u="$(id -un)" '$3 == u {print $1; exit}')}"
  XDG_SESSION_TYPE="$(loginctl show-session "$sid" -p Type --value 2>/dev/null || true)"
  [ -n "$XDG_SESSION_TYPE" ] || XDG_SESSION_TYPE=x11
fi
export XDG_SESSION_TYPE
export QS_THEME="${1:-$(cat "$HOME/.config/qylock/theme" 2>/dev/null || echo clockwork/orbital)}"
export QS_THEME_PATH="$HOME/.local/share/qylock/themes/$QS_THEME"
[ -f "$QS_THEME_PATH/Main.qml" ] || { echo "qylock: Orbital theme is missing at $QS_THEME_PATH" >&2; exit 127; }
exec quickshell -p "$DIR/lock_shell.qml"
