#!/bin/bash

PLUGIN_DIR="$HOME/.config/sketchybar/plugins"
TAILSCALE="/Applications/Tailscale.app/Contents/MacOS/Tailscale"

show_widget() {
    sketchybar --set tailscale drawing=on \
               --set tailscale.divider drawing=on
}

hide_widget() {
    sketchybar --set tailscale drawing=off \
               --set tailscale.divider drawing=off
}

case "$1" in
    up)
        echo "Bringing Tailscale up..."
        # "$TAILSCALE" up
        tailscale up
	sleep 1
        show_widget
        echo "Tailscale is now up."
        ;;
    down)
        echo "Bringing Tailscale down..."
        # "$TAILSCALE" down
        tailscale down
        networksetup -disconnectpppoeservice Tailscale
	hide_widget
        echo "Tailscale is now down."
        ;;
    *)
        # Toggle based on current state
        TAILSCALE_STATUS=$(tailscale status 2>&1)
        if echo "$TAILSCALE_STATUS" | grep -q "Tailscale is stopped"; then
            echo "Tailscale is down, bringing it up..."
            # $TAILSCALE up
            tailscale up
            sleep 1
            show_widget
            echo "Tailscale is now up."
        else
            echo "Tailscale is up, bringing it down..."
            # $TAILSCALE down
            tailscale down
            networksetup -disconnectpppoeservice Tailscale
            hide_widget
            echo "Tailscale is now down."
        fi
        ;;
esac
