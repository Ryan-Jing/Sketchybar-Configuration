#!/bin/bash

PLUGIN_DIR="$HOME/.config/sketchybar/plugins"
POMO_ROOT="${POMO_ROOT:-$HOME/Local/Projects-Local/Languages/Rust-Practice/pomodoro}"
POMO_BIN="${POMO_BIN:-$POMO_ROOT/target/release/pomodoro}"
LOCK_FILE="/tmp/sketchybar_pomodoro.pid"

cleanup_widget() {
    sketchybar --set pomodoro drawing=off \
               --set pomodoro.divider drawing=off
}

clear_lock_file() {
    rm -f "$LOCK_FILE"
}

timer_is_running() {
    if [ ! -f "$LOCK_FILE" ]; then
        return 1
    fi

    pid="$(cat "$LOCK_FILE" 2>/dev/null)"
    case "$pid" in
        ''|*[!0-9]*)
            clear_lock_file
            return 1
            ;;
    esac

    if kill -0 "$pid" 2>/dev/null; then
        return 0
    fi

    clear_lock_file
    return 1
}

stop_pomodoro() {
    if timer_is_running; then
        echo "Stopping Pomodoro Timer..."
        kill "$(cat "$LOCK_FILE")" 2>/dev/null
    fi

    clear_lock_file
    cleanup_widget
    echo "Timer stopped and hidden."
}

case "$1" in
    go)
        # Kill existing if any
        if timer_is_running; then
            kill "$(cat "$LOCK_FILE")" 2>/dev/null
            clear_lock_file
        fi

        # Start new
        echo "Starting Pomodoro Timer..."
        "$POMO_BIN" &
        echo $! > "$LOCK_FILE"
        ;;
    nog)
        stop_pomodoro
        ;;
    *)
        # Toggle: if running, stop; if stopped, start
        if timer_is_running; then
            stop_pomodoro
        else
            # Timer is not running, start it
            echo "Starting Pomodoro Timer..."
            "$POMO_BIN" &
            echo $! > "$LOCK_FILE"
        fi
        ;;
esac
