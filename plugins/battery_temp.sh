#!/bin/bash
# Battery temperature widget — reads the value published by BatteryMonitor.app
# (~/.cache/BatteryMonitor/temperature). Does no sensor work of its own.
#
# Visibility rules:
#   - If the user disabled the widget (`temp off`), it is always hidden.
#   - Otherwise it shows only when the data file exists and is FRESH (the app
#     rewrites it every 30s; a stale file means the app quit/crashed → hide).

CACHE="$HOME/.cache/BatteryMonitor"
ENABLED_FLAG="$CACHE/widget_enabled"
DATA_FILE="$CACHE/temperature"
MAX_AGE=90   # seconds; older than this counts as "no data"

hide() { sketchybar --set battery_temp drawing=off --set battery_temp.divider drawing=off; }

# Disabled by the user → never draw.
[ -f "$ENABLED_FLAG" ] || { hide; exit 0; }

# Need a data file.
[ -f "$DATA_FILE" ] || { hide; exit 0; }

# Freshness check (macOS stat).
mtime=$(stat -f %m "$DATA_FILE" 2>/dev/null)
now=$(date +%s)
if [ -z "$mtime" ] || [ $(( now - mtime )) -gt "$MAX_AGE" ]; then
  hide; exit 0
fi

temp=$(cat "$DATA_FILE" 2>/dev/null)
[ -n "$temp" ] || { hide; exit 0; }

sketchybar --set battery_temp drawing=on label="${temp}°" --set battery_temp.divider drawing=on
