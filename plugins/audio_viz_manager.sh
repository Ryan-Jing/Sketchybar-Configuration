#!/bin/sh

C_PRACTICE_ROOT="${C_PRACTICE_ROOT:-$HOME/Local/Projects-Local/Embedded/C-Practice}"
AUDIO_VIZ_BIN="${AUDIO_VIZ_BIN:-$C_PRACTICE_ROOT/volume/volume}"
AUDIO_PLAYER_STATE_BIN="${AUDIO_PLAYER_STATE_BIN:-$C_PRACTICE_ROOT/volume/player_state}"
AUDIO_VIZ_PID="/tmp/sketchybar_audio_viz.pid"
AUDIO_VIZ_LOG="/tmp/sketchybar_audio_viz.log"
SKETCHYBAR_BIN="${SKETCHYBAR_BIN:-/opt/homebrew/bin/sketchybar}"
JQ_BIN="${JQ_BIN:-/opt/homebrew/bin/jq}"
LOCK_DIR="/tmp/sketchybar_audio_viz_manager.lock"

if ! mkdir "$LOCK_DIR" 2>/dev/null; then
  exit 0
fi

cleanup() {
  rmdir "$LOCK_DIR" 2>/dev/null
}

trap cleanup EXIT INT TERM HUP

read_pid() {
  if [ ! -f "$AUDIO_VIZ_PID" ]; then
    return 1
  fi

  pid="$(cat "$AUDIO_VIZ_PID" 2>/dev/null)"
  case "$pid" in
    ''|*[!0-9]*)
      return 1
      ;;
  esac

  printf '%s\n' "$pid"
  return 0
}

visualizer_running() {
  pid="$(read_pid)" || return 1

  if kill -0 "$pid" 2>/dev/null; then
    return 0
  fi

  rm -f "$AUDIO_VIZ_PID"
  return 1
}

clear_bars() {
  "$SKETCHYBAR_BIN" \
    --set audio.bar1 background.height=1 \
    --set audio.bar2 background.height=1 \
    --set audio.bar3 background.height=1 \
    --set audio.bar4 background.height=1 \
    --set audio.hidden_bar background.height=1 >/dev/null 2>&1
}

show_widget() {
  "$SKETCHYBAR_BIN" \
    --set audio.divider drawing=on \
    --set audio.bar1 drawing=on \
    --set audio.bar2 drawing=on \
    --set audio.bar3 drawing=on \
    --set audio.bar4 drawing=on \
    --set audio.hidden_bar drawing=on >/dev/null 2>&1
}

hide_widget() {
  "$SKETCHYBAR_BIN" \
    --set audio.divider drawing=off \
    --set audio.bar1 drawing=off \
    --set audio.bar2 drawing=off \
    --set audio.bar3 drawing=off \
    --set audio.bar4 drawing=off \
    --set audio.hidden_bar drawing=off >/dev/null 2>&1
}

stop_visualizer() {
  if visualizer_running; then
    pid="$(read_pid)" || pid=""
    if [ -n "$pid" ]; then
      kill "$pid" 2>/dev/null
    fi
  fi

  rm -f "$AUDIO_VIZ_PID"
  clear_bars
}

start_visualizer() {
  if visualizer_running; then
    return 0
  fi

  rm -f "$AUDIO_VIZ_PID"
  "$AUDIO_VIZ_BIN" >"$AUDIO_VIZ_LOG" 2>&1 &
}

if [ ! -x "$AUDIO_VIZ_BIN" ] || [ ! -x "$AUDIO_PLAYER_STATE_BIN" ] || [ ! -x "$JQ_BIN" ]; then
  stop_visualizer
  hide_widget
  exit 0
fi

player_state="$("$AUDIO_PLAYER_STATE_BIN" 2>/dev/null)" || player_state='{"active":false,"playing":false}'
active="$(printf '%s' "$player_state" | "$JQ_BIN" -r '.active // false' 2>/dev/null)"
playing="$(printf '%s' "$player_state" | "$JQ_BIN" -r '.playing // false' 2>/dev/null)"

if [ "$active" = "true" ]; then
  show_widget

  if [ "$playing" = "true" ]; then
    start_visualizer
  else
    stop_visualizer
    show_widget
  fi
else
  stop_visualizer
  hide_widget
fi
