#!/bin/bash

PLUGIN_DIR="$HOME/.config/sketchybar/plugins"
POMO_ROOT="${POMO_ROOT:-$HOME/Local/Projects-Local/Embedded/Rust-Practice/pomodoro}"
POMO_BIN="${POMO_BIN:-$POMO_ROOT/target/release/pomodoro}"
LOCK_FILE="/tmp/sketchybar_pomodoro.pid"

case "$1" in
    go)
        # Kill existing if any
        if [ -f "$LOCK_FILE" ]; then
            kill $(cat "$LOCK_FILE") 2>/dev/null
        fi

        # Start new
        echo "Starting Pomodoro Timer..."
        "$POMO_BIN" &
        echo $! > "$LOCK_FILE"
        ;;
    nog)
        if [ -f "$LOCK_FILE" ]; then
            echo "Stopping Pomodoro Timer..."
            kill $(cat "$LOCK_FILE") 2>/dev/null
            rm "$LOCK_FILE"
        fi
        # Hide the item and the divider
        sketchybar --set pomodoro drawing=off \
                   --set pomodoro.divider drawing=off
        echo "Timer stopped and hidden."
        ;;
    *)
        # Toggle: if running, stop; if stopped, start
        if [ -f "$LOCK_FILE" ]; then
            # Timer is running, stop it
            echo "Stopping Pomodoro Timer..."
            kill $(cat "$LOCK_FILE") 2>/dev/null
            rm "$LOCK_FILE"
            sketchybar --set pomodoro drawing=off \
                       --set pomodoro.divider drawing=off
            echo "Timer stopped and hidden."
        else
            # Timer is not running, start it
            echo "Starting Pomodoro Timer..."
            "$POMO_BIN" &
            echo $! > "$LOCK_FILE"
        fi
        ;;
esac
