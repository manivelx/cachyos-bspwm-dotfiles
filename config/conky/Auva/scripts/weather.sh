#!/bin/bash
# Writes ~/.cache/weather.json for the Auva conky from open-meteo (no API key).
LAT=""; LON=""; LOCATION=""
[ -f "$HOME/.config/eww/weather.conf" ] && . "$HOME/.config/eww/weather.conf"
[ -n "$LAT" ] && [ -n "$LON" ] || exit 0
j=$(curl -sf --max-time 8 "https://api.open-meteo.com/v1/forecast?latitude=$LAT&longitude=$LON&current=temperature_2m,weather_code&timezone=auto") || exit 0
temp=$(printf '%s' "$j" | jq -r '.current.temperature_2m | round'); code=$(printf '%s' "$j" | jq -r '.current.weather_code')
case "$code" in 0) d="clear sky";; 1|2) d="partly cloudy";; 3) d="overcast";; 45|48) d="fog";; 5*) d="drizzle";; 6*|8[0-2]) d="rain";; 7*|8[5-6]) d="snow";; 9*) d="thunderstorm";; *) d="cloudy";; esac
[ -n "$temp" ] && [ "$temp" != "null" ] || exit 0
jq -n --arg t "$temp" --arg d "$d" --arg n "$LOCATION" '{main:{temp:($t|tonumber)}, weather:[{description:$d}], name:$n, sys:{country:"IN"}}' > "$HOME/.cache/weather.json"
