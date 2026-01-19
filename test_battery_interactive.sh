#!/bin/bash

# Interactive battery bar tester
# Use arrow keys to change battery percentage
# Press 'q' to quit and restore normal battery updates

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Battery configuration (must match battery_bar.sh)
TOTAL_WIDTH=50
CAP_WIDTH=6
MIDDLE_WIDTH=$((TOTAL_WIDTH - CAP_WIDTH * 2))

# Start at 50%
PERCENTAGE=50
CHARGING=false

# Function to update battery bar with simulated percentage
update_battery() {
  local PERCENTAGE=$1
  local CHARGING=$2

  # Calculate how many pixels should be "charged" color based on percentage
  TOTAL_CHARGED_PIXELS=$((PERCENTAGE * TOTAL_WIDTH / 100))

  # The left cap is always counted as part of "charged" pixels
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
    LEFT_CAP_COLOR=0xffffffff
    CHARGED_COLOR=0xffffffff
    EMPTY_COLOR=0xffffffff
    RIGHT_CAP_COLOR=0xffffffff
  elif [ "$PERCENTAGE" -ge 90 ]; then
    LEFT_CAP_COLOR=0xffffffff
    CHARGED_COLOR=0xffffffff
    EMPTY_COLOR=0xffffffff
    RIGHT_CAP_COLOR=0xff404040
  elif [ "$PERCENTAGE" -ge 30 ]; then
    LEFT_CAP_COLOR=0xffffffff
    CHARGED_COLOR=0xffffffff
    EMPTY_COLOR=0xff404040
    RIGHT_CAP_COLOR=0xff404040
  elif [ "$PERCENTAGE" -ge 10 ]; then
    LEFT_CAP_COLOR=0xffff0000
    CHARGED_COLOR=0xffff0000
    EMPTY_COLOR=0xff404040
    RIGHT_CAP_COLOR=0xff404040
  elif [ "$PERCENTAGE" -ge 1 ]; then
    LEFT_CAP_COLOR=0xffff0000
    CHARGED_COLOR=0xff404040
    EMPTY_COLOR=0xff404040
    RIGHT_CAP_COLOR=0xff404040
  else
    # 0% - all grey
    LEFT_CAP_COLOR=0xff404040
    CHARGED_COLOR=0xff404040
    EMPTY_COLOR=0xff404040
    RIGHT_CAP_COLOR=0xff404040
  fi

  # Apply colors and widths
  sketchybar --set battery.cap_left background.color=$LEFT_CAP_COLOR
  sketchybar --set battery.charged width=$CHARGED_MIDDLE background.color=$CHARGED_COLOR
  sketchybar --set battery.empty width=$EMPTY_MIDDLE background.color=$EMPTY_COLOR
  sketchybar --set battery.cap_right background.color=$RIGHT_CAP_COLOR
  sketchybar --set battery label="${PERCENTAGE}%"

  # Show/hide charging indicator
  if [ "$CHARGING" = "true" ]; then
    sketchybar --set battery.charging icon.drawing=on
  else
    sketchybar --set battery.charging icon.drawing=off
  fi
}

# Function to display current status
display_status() {
  clear
  echo "╔════════════════════════════════════════════════════════════╗"
  echo "║        Interactive Battery Bar Tester                      ║"
  echo "╚════════════════════════════════════════════════════════════╝"
  echo ""

  # Show current percentage with color
  if [ $PERCENTAGE -ge 90 ]; then
    COLOR=$GREEN
  elif [ $PERCENTAGE -ge 30 ]; then
    COLOR=$YELLOW
  else
    COLOR=$RED
  fi

  echo -e "  Current Battery: ${COLOR}${PERCENTAGE}%${NC}"
  if [ "$CHARGING" = "true" ]; then
    echo -e "  Charging: ${GREEN}⚡ ON${NC}"
  else
    echo -e "  Charging: ${NC}OFF${NC}"
  fi
  echo ""
  echo "  Controls:"
  echo "    ↑ / →  : Increase by 5%"
  echo "    ↓ / ←  : Decrease by 5%"
  echo "    +      : Increase by 1%"
  echo "    -      : Decrease by 1%"
  echo "    0-9    : Jump to 0%, 10%, 20%...90%"
  echo "    c      : Toggle charging indicator"
  echo "    q      : Quit and restore normal battery"
  echo ""
  echo "  Thresholds:"
  echo "    100%     : All white"
  echo "    90-99%   : White + grey right cap"
  echo "    30-89%   : White + grey"
  echo "    10-29%   : Red + grey"
  echo "    0-9%     : Red cap + grey bars"
  echo ""
  echo "  Press a key..."
}

# Cleanup function
cleanup() {
  echo ""
  echo "Restoring normal battery updates..."
  # Trigger the actual battery script to update
  NAME=battery /Users/ryanjing/.config/sketchybar/plugins/battery_bar.sh
  # Reset terminal
  stty sane
  echo "Done!"
  exit 0
}

# Set up trap for cleanup on exit
trap cleanup EXIT INT TERM

# Save terminal settings and configure for reading single characters
stty -echo -icanon time 0 min 0

# Initial update
update_battery $PERCENTAGE $CHARGING
display_status

# Main loop
while true; do
  # Read a single character
  read -r -n 1 key

  # Handle special keys (arrows)
  if [[ $key == $'\x1b' ]]; then
    read -r -n 2 rest
    key="${key}${rest}"
  fi

  case "$key" in
    # Up arrow or Right arrow
    $'\x1b\x5b\x41'|$'\x1b\x5b\x43')
      PERCENTAGE=$((PERCENTAGE + 5))
      ;;
    # Down arrow or Left arrow
    $'\x1b\x5b\x42'|$'\x1b\x5b\x44')
      PERCENTAGE=$((PERCENTAGE - 5))
      ;;
    # Plus key
    '+')
      PERCENTAGE=$((PERCENTAGE + 1))
      ;;
    # Minus key
    '-')
      PERCENTAGE=$((PERCENTAGE - 1))
      ;;
    # Number keys for quick jump
    '0') PERCENTAGE=0 ;;
    '1') PERCENTAGE=10 ;;
    '2') PERCENTAGE=20 ;;
    '3') PERCENTAGE=30 ;;
    '4') PERCENTAGE=40 ;;
    '5') PERCENTAGE=50 ;;
    '6') PERCENTAGE=60 ;;
    '7') PERCENTAGE=70 ;;
    '8') PERCENTAGE=80 ;;
    '9') PERCENTAGE=90 ;;
    # Toggle charging
    'c'|'C')
      if [ "$CHARGING" = "true" ]; then
        CHARGING=false
      else
        CHARGING=true
      fi
      ;;
    # Quit
    'q'|'Q')
      exit 0
      ;;
    *)
      # Ignore other keys
      continue
      ;;
  esac

  # Clamp percentage to 0-100
  if [ $PERCENTAGE -lt 0 ]; then
    PERCENTAGE=0
  fi
  if [ $PERCENTAGE -gt 100 ]; then
    PERCENTAGE=100
  fi

  # Update battery bar
  update_battery $PERCENTAGE $CHARGING
  display_status
done
