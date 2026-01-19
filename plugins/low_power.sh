#!/bin/sh
CURRENT=$(pmset -g | grep lowpowermode | awk '{print $2}')

if [ "$CURRENT" = "1" ]; then
    sudo pmset -a lowpowermode 0
    echo "Low Power Mode: OFF"
else
    sudo pmset -a lowpowermode 1
    echo "Low Power Mode: ON"
fi

~/.config/sketchybar/plugins/battery_bar.sh