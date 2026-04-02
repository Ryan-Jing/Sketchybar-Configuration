#!/bin/sh

HELPER_DIR="$HOME/.config/sketchybar/helpers"

# Check if wifi interface has an IP (fast connectivity check)
IP=$(ipconfig getifaddr en0 2>/dev/null)

WHITE=0xffffffff
DARK_GRAY=0xff404040

if [ -z "$IP" ]; then
  # No connection
  DOT_BOT=$DARK_GRAY
  DOT_MID=$DARK_GRAY
  DOT_TOP=$DARK_GRAY
else
  # Connected - get RSSI from compiled helper
  RSSI=$(${HELPER_DIR}/wifi_rssi 2>/dev/null | cut -d: -f2)

  if [ -z "$RSSI" ] || [ "$RSSI" -eq 0 ] 2>/dev/null; then
    # Connected but can't read signal - assume good
    DOT_BOT=$WHITE
    DOT_MID=$WHITE
    DOT_TOP=$WHITE
  elif [ "$RSSI" -gt -55 ]; then
    # Excellent signal - all dots white
    DOT_BOT=$WHITE
    DOT_MID=$WHITE
    DOT_TOP=$WHITE
  elif [ "$RSSI" -gt -65 ]; then
    # Good signal - bottom and middle white
    DOT_BOT=$WHITE
    DOT_MID=$WHITE
    DOT_TOP=$DARK_GRAY
  elif [ "$RSSI" -gt -80 ]; then
    # Fair signal - only bottom white
    DOT_BOT=$WHITE
    DOT_MID=$DARK_GRAY
    DOT_TOP=$DARK_GRAY
  else
    # Weak signal - all dark gray
    DOT_BOT=$DARK_GRAY
    DOT_MID=$DARK_GRAY
    DOT_TOP=$DARK_GRAY
  fi
fi

sketchybar --set wifi.dot_bot background.color=$DOT_BOT \
           --set wifi.dot_mid background.color=$DOT_MID \
           --set wifi.dot_top background.color=$DOT_TOP
