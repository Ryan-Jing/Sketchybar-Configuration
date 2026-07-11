#!/bin/bash
# Toggle (or explicitly set) the battery temperature SketchyBar widget.
# This only controls whether the widget is ALLOWED to show — it works even when
# no temperature data is available.
#
#   temp          → toggle on/off
#   temp on       → enable
#   temp off      → disable
#   temp status   → print current state
#
# The plugin (battery_temp.sh) still decides whether to actually draw, based on
# whether fresh data exists.

CACHE="$HOME/.cache/BatteryMonitor"
ENABLED_FLAG="$CACHE/widget_enabled"
PLUGIN="$HOME/.config/sketchybar/plugins/battery_temp.sh"
mkdir -p "$CACHE"

is_enabled() { [ -f "$ENABLED_FLAG" ]; }

case "${1:-toggle}" in
  on)      : > "$ENABLED_FLAG" ;;
  off)     rm -f "$ENABLED_FLAG" ;;
  toggle)  if is_enabled; then rm -f "$ENABLED_FLAG"; else : > "$ENABLED_FLAG"; fi ;;
  status)  if is_enabled; then echo "battery temp widget: enabled"; else echo "battery temp widget: disabled"; fi; exit 0 ;;
  *)       echo "usage: temp [on|off|toggle|status]"; exit 1 ;;
esac

# Re-evaluate the widget immediately (safe to call outside sketchybar context).
[ -x "$PLUGIN" ] && "$PLUGIN" >/dev/null 2>&1

if is_enabled; then echo "battery temp widget: enabled"; else echo "battery temp widget: disabled"; fi
