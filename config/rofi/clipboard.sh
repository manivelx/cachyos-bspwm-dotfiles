#!/bin/bash
# Super+V: clipboard history card. Press Super+V again (or Esc) to close.
RUNTIME=${XDG_RUNTIME_DIR:-"$HOME/.cache"}
mkdir -p "$RUNTIME"
PIDFILE="$RUNTIME/mr-clipboard-rofi.pid"
if [ -r "$PIDFILE" ]; then
  read -r oldpid < "$PIDFILE"
  if [[ "$oldpid" =~ ^[0-9]+$ ]] && kill -0 "$oldpid" 2>/dev/null; then
    kill "$oldpid" 2>/dev/null || true
    rm -f "$PIDFILE"
    exit 0
  fi
  rm -f "$PIDFILE"
fi
D="$HOME/.config/rofi/mr-clipd"
pgrep -f "mr-clipd daemon" >/dev/null || { python3 "$D" daemon >/dev/null 2>&1 & sleep 0.6; }
[ "$(python3 "$D" count)" -eq 0 ] && { notify-send -u low "Clipboard" "History is empty - copy something first"; exit 0; }
tmp=$(mktemp "$RUNTIME/mr-clipboard.XXXXXX")
items=$(mktemp "$RUNTIME/mr-clipboard-items.XXXXXX")
python3 "$D" list >"$items"
rofi -dmenu -i -no-custom -show-icons -format i -p "" -mesg "Clipboard history" \
      -kb-cancel "Escape,Control+g,Super+v" -theme "$HOME/.config/rofi/clipboard.rasi" <"$items" >"$tmp" &
pid=$!
rm -f "$items"
wait "$pid" || true
rm -f "$PIDFILE"
sel=$(cat "$tmp" 2>/dev/null); rm -f "$tmp"
[ -z "$sel" ] && exit 0
python3 "$D" pick "$sel"; sleep 0.15
command -v xdotool >/dev/null && xdotool key --clearmodifiers ctrl+v
