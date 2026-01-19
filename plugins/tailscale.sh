#!/bin/bash

TAILSCALE="/Applications/Tailscale.app/Contents/MacOS/Tailscale"

# Check if Tailscale is running and connected
TAILSCALE_STATUS=$("$TAILSCALE" status 2>&1)

if echo "$TAILSCALE_STATUS" | grep -q "Tailscale is stopped"; then
    # Tailscale is down - hide the widget
    sketchybar --set tailscale drawing=off \
               --set tailscale.divider drawing=off
elif echo "$TAILSCALE_STATUS" | grep -q "not logged in"; then
    # Tailscale is not logged in - hide the widget
    sketchybar --set tailscale drawing=off \
               --set tailscale.divider drawing=off
else
    # Tailscale is up - show the widget
    sketchybar --set tailscale drawing=on \
               --set tailscale.divider drawing=on
fi
