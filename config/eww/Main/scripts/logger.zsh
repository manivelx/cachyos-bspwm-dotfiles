#!/usr/bin/env zsh

function _set_vars() {
  typeset -gx DUNST_CACHE_DIR="$HOME/.cache/dunst"
  typeset -gx DUNST_LOG="$DUNST_CACHE_DIR/notifications.txt"
  typeset -gx ICON_THEME="Papirus"
  typeset -gx SPOTIFY_TITLE="$(playerctl --player=spotify metadata --format '{{ title }}' 2>/dev/null)"
}
_set_vars

function _unset_vars() {
  unset DUNST_CACHE_DIR
  unset DUNST_LOG
}

mkdir -p -- "$DUNST_CACHE_DIR" 2>/dev/null
touch "$DUNST_LOG" 2>/dev/null

# Escape untrusted notification data before embedding it in a Yuck string.
function yuck_escape() {
  local value="$1"
  value="${value//$'\\n'/ }"
  value="${value//$'\\r'/ }"
  value="$(printf '%s' "$value" | LC_ALL=C tr -d '\\001-\\010\\013\\014\\016-\\037\\177')"
  value="${value//\\\\/\\\\\\\\}"
  value="${value//\\"/\\\\\"}"
  print -rn -- "$value"
}

function create_cache() {
  local urgency summary body app_name safe_app icon_path fixed_body fixed_summary
  local escaped_summary escaped_body escaped_app escaped_icon class_name

  # Dunst IDs are interpolated into both an attribute and a shell command.
  [[ "${DUNST_ID:-}" == <-> ]] || return 0

  case "${DUNST_URGENCY:-}" in
    LOW|NORMAL|CRITICAL) urgency="$DUNST_URGENCY" ;;
    *) urgency="OTHER" ;;
  esac

  app_name="${DUNST_APP_NAME:-Unknown}"
  summary="${DUNST_SUMMARY:-Summary unavailable.}"
  body="${DUNST_BODY:-Body unavailable.}"

  # Preserve the existing HTML entity decoding, then escape for Yuck.
  body="$(print -r -- "$body" | sed -e 's/&amp;/\\&/g; s/&lt;/</g; s/&gt;/>/g; s/&quot;/"/g; s/&#39;/'"'"'/g')"

  # Discord web notifications: use the third body line.
  if [[ "$DUNST_BODY" == *discord* ]]; then
    fixed_body="$(printf '%s\\n' "$DUNST_BODY" | awk 'NR == 3 { print; exit }')"
    if [[ ${#fixed_body} -ge 30 ]]; then
      body="${fixed_body[1,30]} ..."
    else
      body="$fixed_body"
    fi
  fi

  # Spotify notifications are intentionally shortened.
  if [[ "$app_name" == "Spotify" ]]; then
    if [[ ${#DUNST_BODY} -ge 30 ]]; then
      fixed_body="${DUNST_BODY[1,30]}"
      body="$fixed_body ..."
    else
      body="$DUNST_BODY"
    fi
    if [[ ${#DUNST_SUMMARY} -ge 25 ]]; then
      fixed_summary="${DUNST_SUMMARY[1,25]}"
      summary="$fixed_summary ..."
    else
      summary="$DUNST_SUMMARY"
    fi
  fi

  if [[ -z "${DUNST_ICON_PATH:-}" ]]; then
    icon_path="/usr/share/icons/Papirus/128x128/apps/$app_name.svg"
  else
    icon_path="${DUNST_ICON_PATH//32x32/48x48}"
  fi

  if [[ "$app_name" == "Spotify" ]]; then
    icon_path="$HOME/.cache/temp-$SPOTIFY_TITLE.png"
  fi

  # Restrict the CSS class fragment to a conservative identifier alphabet.
  safe_app="${app_name//[^A-Za-z0-9_-]/_}"
  class_name="notification-card notification-card-$urgency notification-card-$safe_app"

  escaped_summary="$(yuck_escape "$summary")"
  escaped_body="$(yuck_escape "$body")"
  escaped_app="$(yuck_escape "$app_name")"
  escaped_icon="$(yuck_escape "$icon_path")"

  {
    printf '(notification-card :class "%s" :SL "%s" :L "dunstctl history-pop %s" :body "%s" :summary "%s" :image "%s" :application "%s")\\n' \
      "$class_name" "$DUNST_ID" "$DUNST_ID" "$escaped_body" "$escaped_summary" "$escaped_icon" "$escaped_app"
    cat -- "$DUNST_LOG"
  } > "$DUNST_LOG.tmp" && mv -- "$DUNST_LOG.tmp" "$DUNST_LOG"
}

function compile_caches() { tr '\\n' ' ' < "$DUNST_LOG" }

function make_literal() {
  local caches="$(compile_caches)"
  [[ "$caches" == "" ]] \\
    && print '(box :class "notifications-empty-box" :height 450 :orientation "vertical" :space-evenly "false" (image :class "notifications-empty-banner" :valign "end" :vexpand true :path "Main/images/no-notifications.svg" :image-width 190 :image-height 190) (label :vexpand true :valign "start" :wrap true :class "notifications-empty-label" :text "No Notifications :("))' \\
    || print "(scroll :height 450 :vscroll true (box :orientation 'vertical' :class 'notification-scroll-box' :spacing 20 :space-evenly 'false' $caches))"
}

function clear_logs() {
  killall dunst 2>/dev/null
  dunst & disown
  print > "$DUNST_LOG"
  rm -f -- "$HOME"/.cache/temp*.png
}

function pop() { sed -i '1d' "$DUNST_LOG" }
function drop() { sed -i '$d' "$DUNST_LOG" }

function remove_line() {
  [[ "${1:-}" == <-> ]] || return 0
  sed -i "/SL \"$1\"/d" "$DUNST_LOG"
}

function critical_count() {
  local crits total
  crits="$(grep -c CRITICAL "$DUNST_LOG" 2>/dev/null || true)"
  total="$(wc -l < "$DUNST_LOG")"
  (( total == 0 )) && print 0 || print $(((crits * 100) / total))
}

function normal_count() {
  local norms total
  norms="$(grep -c NORMAL "$DUNST_LOG" 2>/dev/null || true)"
  total="$(wc -l < "$DUNST_LOG")"
  (( total == 0 )) && print 0 || print $(((norms * 100) / total))
}

function low_count() {
  local lows total
  lows="$(grep -c LOW "$DUNST_LOG" 2>/dev/null || true)"
  total="$(wc -l < "$DUNST_LOG")"
  (( total == 0 )) && print 0 || print $(((lows * 100) / total))
}

function subscribe() {
  make_literal
  local lines new
  lines="$(wc -l < "$DUNST_LOG")"
  while sleep 0.1; do
    new="$(wc -l < "$DUNST_LOG")"
    [[ "$lines" -ne "$new" ]] && lines="$new" && print
  done | while read -r _; do make_literal; done
}

case "${1:-}" in
  pop) pop ;;
  drop) drop ;;
  clear) clear_logs ;;
  subscribe) subscribe ;;
  rm_id) remove_line "${2:-}" ;;
  crits) critical_count ;;
  lows) low_count ;;
  norms) normal_count ;;
  *) create_cache ;;
esac

sed -i '/^$/d' "$DUNST_LOG"
_unset_vars

# vim:ft=zsh
