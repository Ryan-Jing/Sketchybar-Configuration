#!/bin/bash

set -u

C_PRACTICE_ROOT="${C_PRACTICE_ROOT:-$HOME/Local/Projects-Local/Languages/C-Practice}"
AUDIO_VIZ_BIN="${AUDIO_VIZ_BIN:-$C_PRACTICE_ROOT/volume/volume}"
AUDIO_PLAYER_STATE_BIN="${AUDIO_PLAYER_STATE_BIN:-$C_PRACTICE_ROOT/volume/player_state}"
AUDIO_VIZ_PID_FILE="${AUDIO_VIZ_PID_FILE:-/tmp/sketchybar_audio_viz.pid}"
AUDIO_LAST_AUDIO_FILE="${AUDIO_LAST_AUDIO_FILE:-/tmp/sketchybar_audio_viz_last_audio}"
AUDIO_LAST_PROBE_FILE="${AUDIO_LAST_PROBE_FILE:-/tmp/sketchybar_audio_viz_last_probe}"
AUDIO_SUPPRESSED_SESSION_FILE="${AUDIO_SUPPRESSED_SESSION_FILE:-/tmp/sketchybar_audio_viz_suppressed_session}"
SKETCHYBAR_BIN="${SKETCHYBAR_BIN:-/opt/homebrew/bin/sketchybar}"

DURATION_SECONDS="${1:-120}"
POLL_INTERVAL_SECONDS="${POLL_INTERVAL_SECONDS:-0.25}"
LOG_FILE="${LOG_FILE:-/tmp/sketchybar_audio_profile_$(date +%Y%m%d_%H%M%S).log}"

if [ "$DURATION_SECONDS" = "-h" ] || [ "$DURATION_SECONDS" = "--help" ]; then
  cat <<'EOF'
Usage:
  ./test_audio_viz_monitor.sh [duration_seconds]

Examples:
  ./test_audio_viz_monitor.sh 180
  POLL_INTERVAL_SECONDS=0.2 ./test_audio_viz_monitor.sh 90
  LOG_FILE=/tmp/audio_debug.log ./test_audio_viz_monitor.sh 300

What it logs:
  - volume process transitions (normal vs --probe)
  - pid file changes
  - last-audio and last-probe timestamp file changes
  - suppressed-session changes
  - player_state JSON changes
  - optional SketchyBar item drawing changes (if sketchybar and jq are present)
EOF
  exit 0
fi

if ! [[ "$DURATION_SECONDS" =~ ^[0-9]+$ ]]; then
  echo "Duration must be an integer number of seconds."
  exit 1
fi

if [ ! -x "$AUDIO_VIZ_BIN" ]; then
  echo "Missing executable: $AUDIO_VIZ_BIN"
  exit 1
fi

if [ ! -x "$AUDIO_PLAYER_STATE_BIN" ]; then
  echo "Missing executable: $AUDIO_PLAYER_STATE_BIN"
  exit 1
fi

timestamp() {
  date '+%Y-%m-%d %H:%M:%S'
}

read_file_value() {
  local path="$1"
  if [ -f "$path" ]; then
    cat "$path" 2>/dev/null || true
  else
    echo "<missing>"
  fi
}

query_drawing_state() {
  if [ ! -x "$SKETCHYBAR_BIN" ]; then
    echo "<sketchybar-missing>"
    return
  fi

  if command -v jq >/dev/null 2>&1; then
    local d1 d2 d3 d4
    d1="$($SKETCHYBAR_BIN --query audio.bar1 2>/dev/null | jq -r '.drawing // "unknown"' 2>/dev/null)"
    d2="$($SKETCHYBAR_BIN --query audio.bar2 2>/dev/null | jq -r '.drawing // "unknown"' 2>/dev/null)"
    d3="$($SKETCHYBAR_BIN --query audio.bar3 2>/dev/null | jq -r '.drawing // "unknown"' 2>/dev/null)"
    d4="$($SKETCHYBAR_BIN --query audio.bar4 2>/dev/null | jq -r '.drawing // "unknown"' 2>/dev/null)"
    echo "bar1=$d1 bar2=$d2 bar3=$d3 bar4=$d4"
  else
    echo "<jq-missing>"
  fi
}

classify_volume_processes() {
  local pids pid cmd
  local normal_count=0
  local probe_count=0

  pids="$(pgrep -f "$AUDIO_VIZ_BIN" 2>/dev/null || true)"

  if [ -z "$pids" ]; then
    echo "0 0 -"
    return
  fi

  while IFS= read -r pid; do
    [ -z "$pid" ] && continue
    cmd="$(ps -o command= -p "$pid" 2>/dev/null || true)"
    if [[ "$cmd" == *"--probe"* ]]; then
      probe_count=$((probe_count + 1))
    else
      normal_count=$((normal_count + 1))
    fi
  done <<< "$pids"

  echo "$normal_count $probe_count $(echo "$pids" | tr '\n' ',' | sed 's/,$//')"
}

start_epoch="$(date +%s)"
end_epoch=$((start_epoch + DURATION_SECONDS))

echo "$(timestamp) monitor-start duration=${DURATION_SECONDS}s poll=${POLL_INTERVAL_SECONDS}s" | tee -a "$LOG_FILE"
echo "$(timestamp) binaries volume=$AUDIO_VIZ_BIN player_state=$AUDIO_PLAYER_STATE_BIN" | tee -a "$LOG_FILE"

audio_transition_count=0
probe_transition_count=0
pidfile_change_count=0
player_state_change_count=0
suppressed_change_count=0

prev_counts=""
prev_pid_file=""
prev_last_audio=""
prev_last_probe=""
prev_suppressed=""
prev_player_state=""
prev_drawing=""

echo "Press Ctrl+C to stop early."

while true; do
  now_epoch="$(date +%s)"
  if [ "$now_epoch" -ge "$end_epoch" ]; then
    break
  fi

  counts="$(classify_volume_processes)"
  if [ "$counts" != "$prev_counts" ]; then
    current_normal="$(echo "$counts" | awk '{print $1}')"
    current_probe="$(echo "$counts" | awk '{print $2}')"
    pids="$(echo "$counts" | cut -d' ' -f3-)"

    if [ -n "$prev_counts" ]; then
      prev_normal="$(echo "$prev_counts" | awk '{print $1}')"
      prev_probe="$(echo "$prev_counts" | awk '{print $2}')"
      if [ "$current_normal" != "$prev_normal" ]; then
        audio_transition_count=$((audio_transition_count + 1))
      fi
      if [ "$current_probe" != "$prev_probe" ]; then
        probe_transition_count=$((probe_transition_count + 1))
      fi
    fi

    echo "$(timestamp) volume-processes normal=$current_normal probe=$current_probe pids=$pids" | tee -a "$LOG_FILE"
    prev_counts="$counts"
  fi

  pid_file="$(read_file_value "$AUDIO_VIZ_PID_FILE")"
  if [ "$pid_file" != "$prev_pid_file" ]; then
    pidfile_change_count=$((pidfile_change_count + 1))
    echo "$(timestamp) pid-file value=$pid_file" | tee -a "$LOG_FILE"
    prev_pid_file="$pid_file"
  fi

  last_audio="$(read_file_value "$AUDIO_LAST_AUDIO_FILE")"
  if [ "$last_audio" != "$prev_last_audio" ]; then
    echo "$(timestamp) last-audio epoch=$last_audio" | tee -a "$LOG_FILE"
    prev_last_audio="$last_audio"
  fi

  last_probe="$(read_file_value "$AUDIO_LAST_PROBE_FILE")"
  if [ "$last_probe" != "$prev_last_probe" ]; then
    echo "$(timestamp) last-probe epoch=$last_probe" | tee -a "$LOG_FILE"
    prev_last_probe="$last_probe"
  fi

  suppressed="$(read_file_value "$AUDIO_SUPPRESSED_SESSION_FILE")"
  if [ "$suppressed" != "$prev_suppressed" ]; then
    suppressed_change_count=$((suppressed_change_count + 1))
    echo "$(timestamp) suppressed-session value=$suppressed" | tee -a "$LOG_FILE"
    prev_suppressed="$suppressed"
  fi

  player_state="$("$AUDIO_PLAYER_STATE_BIN" 2>/dev/null || echo '{"active":false,"playing":false,"error":"player_state_failed"}')"
  if [ "$player_state" != "$prev_player_state" ]; then
    player_state_change_count=$((player_state_change_count + 1))
    echo "$(timestamp) player-state json=$player_state" | tee -a "$LOG_FILE"
    prev_player_state="$player_state"
  fi

  drawing_state="$(query_drawing_state)"
  if [ "$drawing_state" != "$prev_drawing" ]; then
    echo "$(timestamp) widget-drawing $drawing_state" | tee -a "$LOG_FILE"
    prev_drawing="$drawing_state"
  fi

  sleep "$POLL_INTERVAL_SECONDS"
done

echo "$(timestamp) monitor-stop" | tee -a "$LOG_FILE"
echo "$(timestamp) summary audio_transitions=$audio_transition_count probe_transitions=$probe_transition_count pidfile_changes=$pidfile_change_count player_state_changes=$player_state_change_count suppressed_changes=$suppressed_change_count" | tee -a "$LOG_FILE"
echo "Log saved to: $LOG_FILE"
