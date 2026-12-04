#!/usr/bin/env bash
# Super+V: clipboard history card. Press Super+V again (or Esc) to close.
RUNTIME=${XDG_RUNTIME_DIR:-"$HOME/.cache"}
mkdir -p -- "$RUNTIME"
PIDFILE="$RUNTIME/mr-clipboard-rofi.pid"
if [[ -r "$PIDFILE" ]]; then
  read -r oldpid < "$PIDFILE"
  if [[ "$oldpid" =~ ^[0-9]+$ ]] && kill -0 "$oldpid" 2>/dev/null; then
    process_name="$(ps -p "$oldpid" -o comm= 2>/dev/null | tr -d '[:space:]')"
    if [[ "$process_name" == rofi ]]; then
      kill "$oldpid" 2>/dev/null || true
      rm -f -- "$PIDFILE"
      exit 0
    fi
  fi
  rm -f -- "$PIDFILE"
fi
D="$HOME/.config/rofi/mr-clipd"
pgrep -f "mr-clipd daemon" >/dev/null || { python3 "$D" daemon >/dev/null 2>&1 & sleep 0.6; }
[ "$(python3 "$D" count)" -eq 0 ] && { notify-send -u low "Clipboard" "History is empty - copy something first"; exit 0; }
tmp="$(mktemp "$RUNTIME/mr-clipboard.XXXXXX")"
items="$(mktemp "$RUNTIME/mr-clipboard-items.XXXXXX")"
python3 "$D" list > "$items"
rofi -dmenu -i -no-custom -show-icons -format i -p "" -mesg "Clipboard history" \
      -kb-cancel "Escape,Control+g,Super+v" -theme "$HOME/.config/rofi/clipboard.rasi" < "$items" > "$tmp" &
pid=$!
umask 077
printf '%s\n' "$pid" > "$PIDFILE"
cleanup() {
  local owner=""
  if [[ -r "$PIDFILE" ]]; then
    read -r owner < "$PIDFILE" || true
    [[ "$owner" == "$pid" ]] && rm -f -- "$PIDFILE"
  fi
  rm -f -- "$items" "$tmp"
}
trap cleanup EXIT
rm -f -- "$items"
wait "$pid" || true
sel="$(cat "$tmp" 2>/dev/null || true)"
[[ -n "$sel" ]] || exit 0
python3 "$D" pick "$sel"
sleep 0.15
command -v xdotool >/dev/null 2>&1 && xdotool key --clearmodifiers ctrl+v
