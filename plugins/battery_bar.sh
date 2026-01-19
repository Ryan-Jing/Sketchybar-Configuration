#!/bin/sh

PERCENTAGE="$(pmset -g batt | grep -Eo "\d+%" | cut -d% -f1)"
CHARGING="$(pmset -g batt | grep 'AC Power')"
LOWPOWER="$(pmset -g | grep lowpowermode | awk '{print $2}')"

# Automatically turn off Low Power Mode when charging
if [ "$CHARGING" != "" ] && [ "$LOWPOWER" = "1" ]; then
  sudo pmset -a lowpowermode 0
  LOWPOWER="0"
fi

if [ "$PERCENTAGE" = "" ]; then
  exit 0
fi

# Total battery bar width in pixels (with circular caps)
TOTAL_WIDTH=50
CAP_WIDTH=6
MIDDLE_WIDTH=$((TOTAL_WIDTH - CAP_WIDTH * 2))

# Calculate how many pixels should be "charged" color based on percentage
# This accounts for the total visual width including caps
TOTAL_CHARGED_PIXELS=$((PERCENTAGE * TOTAL_WIDTH / 100))

# The left cap is always counted as part of "charged" pixels (unless <10%)
# So charged_middle = total_charged_pixels - left_cap_width
CHARGED_MIDDLE=$((TOTAL_CHARGED_PIXELS - CAP_WIDTH))

# Ensure charged_middle doesn't go negative or exceed middle_width
if [ $CHARGED_MIDDLE -lt 0 ]; then
  CHARGED_MIDDLE=0
fi
if [ $CHARGED_MIDDLE -gt $MIDDLE_WIDTH ]; then
  CHARGED_MIDDLE=$MIDDLE_WIDTH
fi

EMPTY_MIDDLE=$((MIDDLE_WIDTH - CHARGED_MIDDLE))

# Determine colors based on percentage thresholds
if [ "$PERCENTAGE" -eq 100 ]; then
  # 100% - all white (left cap + full bar + right cap)
  LEFT_CAP_COLOR=0xffffffff
  CHARGED_COLOR=0xffffffff
  EMPTY_COLOR=0xffffffff
  RIGHT_CAP_COLOR=0xffffffff
elif [ "$PERCENTAGE" -ge 90 ]; then
  # 90-99% - white bars, grey right cap
  LEFT_CAP_COLOR=0xffffffff
  CHARGED_COLOR=0xffffffff
  EMPTY_COLOR=0xffffffff  # Empty bar also white
  RIGHT_CAP_COLOR=0xff404040  # Grey right cap
elif [ "$PERCENTAGE" -ge 30 ]; then
  # 30-89% - white charged, grey empty
  LEFT_CAP_COLOR=0xffffffff
  CHARGED_COLOR=0xffffffff
  EMPTY_COLOR=0xff404040
  RIGHT_CAP_COLOR=0xff404040
elif [ "$PERCENTAGE" -ge 10 ]; then
  # 10-29% - red charged, grey empty
  LEFT_CAP_COLOR=0xffff0000
  CHARGED_COLOR=0xffff0000
  EMPTY_COLOR=0xff404040
  RIGHT_CAP_COLOR=0xff404040
elif [ "$PERCENTAGE" -ge 1 ]; then
  # 1-9% - red cap, grey charged bar, grey empty
  LEFT_CAP_COLOR=0xffff0000
  CHARGED_COLOR=0xff404040  # Grey charged bar
  EMPTY_COLOR=0xff404040
  RIGHT_CAP_COLOR=0xff404040
else
  # 0% - all grey
  LEFT_CAP_COLOR=0xff404040
  CHARGED_COLOR=0xff404040
  EMPTY_COLOR=0xff404040
  RIGHT_CAP_COLOR=0xff404040
fi

# Determine icon visibility (charging vs low power mode)
# These will be applied together at the end to avoid jitter
if [ "$CHARGING" != "" ]; then
  CHARGING_VISIBLE=on
  LOWPOWER_VISIBLE=off
elif [ "$LOWPOWER" = "1" ]; then
  CHARGING_VISIBLE=off
  LOWPOWER_VISIBLE=on
else
  CHARGING_VISIBLE=off
  LOWPOWER_VISIBLE=off
fi

# Apply colors and widths
sketchybar --set battery.cap_left \
  background.color=$LEFT_CAP_COLOR

sketchybar --set battery.charged \
  width=$CHARGED_MIDDLE \
  background.color=$CHARGED_COLOR

sketchybar --set battery.empty \
  width=$EMPTY_MIDDLE \
  background.color=$EMPTY_COLOR

sketchybar --set battery.cap_right \
  background.color=$RIGHT_CAP_COLOR

# Update percentage label and both icons atomically to avoid jitter
sketchybar --set battery label="${PERCENTAGE}%" \
           --set battery.charging icon.drawing=$CHARGING_VISIBLE \
           --set battery.low_power icon.drawing=$LOWPOWER_VISIBLE
