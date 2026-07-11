#!/bin/zsh

tailscale_active() {
  ifconfig 2>/dev/null | awk '
    /^[a-z0-9]+:/ {
      iface=$1
      sub(":", "", iface)
    }

    iface ~ /^utun/ && $1 == "inet" {
      split($2, octets, ".")
      if (octets[1] == 100 && octets[2] >= 64 && octets[2] <= 127) {
        found=1
      }
    }

    END {
      exit found ? 0 : 1
    }
  '
}

if tailscale_active; then
  sketchybar --set tailscale drawing=on \
             --set tailscale.divider drawing=on
else
  sketchybar --set tailscale drawing=off \
             --set tailscale.divider drawing=off
fi