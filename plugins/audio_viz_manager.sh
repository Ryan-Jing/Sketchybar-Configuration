#!/bin/sh

C_PRACTICE_ROOT="${C_PRACTICE_ROOT:-$HOME/Local/Projects-Local/Languages/C-Practice}"
AUDIO_VIZ_BIN="${AUDIO_VIZ_BIN:-$C_PRACTICE_ROOT/volume/volume}"
AUDIO_PLAYER_STATE_BIN="${AUDIO_PLAYER_STATE_BIN:-$C_PRACTICE_ROOT/volume/player_state}"
AUDIO_VIZ_PID="/tmp/sketchybar_audio_viz.pid"
AUDIO_VIZ_LOG="/tmp/sketchybar_audio_viz.log"
AUDIO_LAST_AUDIO_FILE="/tmp/sketchybar_audio_viz_last_audio"
AUDIO_LAST_PROBE_FILE="/tmp/sketchybar_audio_viz_last_probe"
AUDIO_SUPPRESSED_SESSION_FILE="/tmp/sketchybar_audio_viz_suppressed_session"
AUDIO_VIZ_LOG_MAX_BYTES="${AUDIO_VIZ_LOG_MAX_BYTES:-15728640}"
AUDIO_VIZ_MANAGER_LOG_MAX_BYTES="${AUDIO_VIZ_MANAGER_LOG_MAX_BYTES:-5242880}"
AUDIO_SILENCE_TIMEOUT_SECONDS="${AUDIO_SILENCE_TIMEOUT_SECONDS:-10}"
AUDIO_VIZ_PROBE_DURATION_MS="${AUDIO_VIZ_PROBE_DURATION_MS:-750}"
AUDIO_VIZ_PROBE_COOLDOWN_SECONDS="${AUDIO_VIZ_PROBE_COOLDOWN_SECONDS:-10}"
AUDIO_VIZ_IDLE_PROBE_COOLDOWN_SECONDS="${AUDIO_VIZ_IDLE_PROBE_COOLDOWN_SECONDS:-60}"
AUDIO_VIZ_DEBUG="${AUDIO_VIZ_DEBUG:-NO}"
AUDIO_VIZ_MANAGER_LOG="${AUDIO_VIZ_MANAGER_LOG:-/tmp/sketchybar_audio_viz_manager.log}"
SKETCHYBAR_BIN="${SKETCHYBAR_BIN:-/opt/homebrew/bin/sketchybar}"
JQ_BIN="${JQ_BIN:-/opt/homebrew/bin/jq}"
PGREP_BIN="${PGREP_BIN:-/usr/bin/pgrep}"
LOCK_DIR="/tmp/sketchybar_audio_viz_manager.lock"

if ! mkdir "$LOCK_DIR" 2>/dev/null; then
  exit 0
fi

cleanup() {
  rmdir "$LOCK_DIR" 2>/dev/null
}

trap cleanup EXIT INT TERM HUP

debug_enabled() {
  case "$AUDIO_VIZ_DEBUG" in
    1|true|TRUE|yes|YES|on|ON)
      return 0
      ;;
  esac

  return 1
}

trim_log_file() {
  file_path="$1"
  max_bytes="$2"

  [ -f "$file_path" ] || return 0

  current_size="$(/usr/bin/wc -c < "$file_path" 2>/dev/null | tr -d '[:space:]')"
  case "$current_size" in
    ''|*[!0-9]*)
      return 0
      ;;
  esac

  [ "$current_size" -le "$max_bytes" ] && return 0

  keep_bytes=$((max_bytes * 3 / 4))
  if [ "$keep_bytes" -le 0 ]; then
    keep_bytes="$max_bytes"
  fi

  tmp_file="$(mktemp "${file_path}.XXXXXX")" || return 0

  if ! /usr/bin/tail -c "$keep_bytes" "$file_path" > "$tmp_file" 2>/dev/null; then
    rm -f "$tmp_file"
    return 0
  fi

  # Truncate in place so a long-lived writer keeps the same inode and can
  # continue appending without needing a restart.
  cat "$tmp_file" > "$file_path"
  rm -f "$tmp_file"
}

maintain_audio_logs() {
  trim_log_file "$AUDIO_VIZ_LOG" "$AUDIO_VIZ_LOG_MAX_BYTES"
  trim_log_file "$AUDIO_VIZ_MANAGER_LOG" "$AUDIO_VIZ_MANAGER_LOG_MAX_BYTES"
}

log_debug() {
  debug_enabled || return 0
  trim_log_file "$AUDIO_VIZ_MANAGER_LOG" "$AUDIO_VIZ_MANAGER_LOG_MAX_BYTES"
  timestamp="$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'unknown-time')"
  printf '%s [audio_viz_manager] %s\n' "$timestamp" "$*" >>"$AUDIO_VIZ_MANAGER_LOG"
}

clear_suppressed_session() {
  if [ -f "$AUDIO_SUPPRESSED_SESSION_FILE" ]; then
    rm -f "$AUDIO_SUPPRESSED_SESSION_FILE"
    log_debug "cleared suppressed session"
  fi
}

read_suppressed_session() {
  if [ ! -f "$AUDIO_SUPPRESSED_SESSION_FILE" ]; then
    return 1
  fi

  cat "$AUDIO_SUPPRESSED_SESSION_FILE" 2>/dev/null
}

session_is_suppressed() {
  suppressed_session="$(read_suppressed_session)" || return 1
  [ "$suppressed_session" = "$session_fingerprint" ]
}

write_suppressed_session() {
  printf '%s\n' "$session_fingerprint" >"$AUDIO_SUPPRESSED_SESSION_FILE"
  log_debug "suppressed session fingerprint=$session_fingerprint"
}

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

  log_debug "removing stale pid file for pid=$pid"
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

list_visualizer_pids() {
  # Every running visualizer instance, excluding short-lived --probe runs.
  "$PGREP_BIN" -f "$AUDIO_VIZ_BIN" 2>/dev/null | while read -r candidate; do
    case "$(ps -o command= -p "$candidate" 2>/dev/null)" in
      *--probe*) ;;
      *) printf '%s\n' "$candidate" ;;
    esac
  done
}

stop_visualizer() {
  pid="$(read_pid)" || pid=""
  [ -n "$pid" ] && log_debug "stopping visualizer pid=$pid"

  # Kill the tracked pid AND any orphaned instances. Only the tracked pid is
  # recorded in the pid file, so an untracked leftover would otherwise keep its
  # CoreAudio tap alive forever and pin coreaudiod. Reaping every instance here
  # is what prevents that accumulation.
  strays="$(list_visualizer_pids)"
  if [ -n "$strays" ]; then
    printf '%s\n' "$strays" | xargs kill 2>/dev/null
  fi

  rm -f "$AUDIO_VIZ_PID"
  clear_bars
}

restart_visualizer() {
  stop_visualizer
  start_visualizer
}

start_visualizer() {
  if visualizer_running; then
    log_debug "visualizer already running"
    return 0
  fi

  maintain_audio_logs
  rm -f "$AUDIO_VIZ_PID"
  log_debug "starting visualizer binary=$AUDIO_VIZ_BIN log=$AUDIO_VIZ_LOG"
  AUDIO_VIZ_DEBUG="$AUDIO_VIZ_DEBUG" "$AUDIO_VIZ_BIN" >"$AUDIO_VIZ_LOG" 2>&1 &
  # Record the pid synchronously. The binary also writes this file, but only
  # after it has started; recording $! here closes the window in which an
  # overlapping manager invocation would see "not running" and double-spawn.
  printf '%s\n' "$!" >"$AUDIO_VIZ_PID"
}

read_last_audio_epoch() {
  if [ ! -f "$AUDIO_LAST_AUDIO_FILE" ]; then
    return 1
  fi

  epoch="$(cat "$AUDIO_LAST_AUDIO_FILE" 2>/dev/null)"
  case "$epoch" in
    ''|*[!0-9]*)
      return 1
      ;;
  esac

  printf '%s\n' "$epoch"
  return 0
}

read_last_probe_epoch() {
  if [ ! -f "$AUDIO_LAST_PROBE_FILE" ]; then
    return 1
  fi

  epoch="$(cat "$AUDIO_LAST_PROBE_FILE" 2>/dev/null)"
  case "$epoch" in
    ''|*[!0-9]*)
      return 1
      ;;
  esac

  printf '%s\n' "$epoch"
  return 0
}

write_last_probe_epoch() {
  now_epoch="$(date +%s 2>/dev/null)"
  case "$now_epoch" in
    ''|*[!0-9]*)
      return 1
      ;;
  esac

  printf '%s\n' "$now_epoch" >"$AUDIO_LAST_PROBE_FILE"
  return 0
}

probe_triggered_by_event() {
  case "${SENDER:-}" in
    media_change|system_woke)
      return 0
      ;;
  esac

  return 1
}

audio_probe_on_cooldown() {
  probe_cooldown_seconds="$1"
  allow_missing_probe="$2"
  probe_age_seconds=""
  last_probe_epoch="$(read_last_probe_epoch)" || {
    probe_age_seconds="missing"
    [ "$allow_missing_probe" = "1" ] && return 1
    return 0
  }
  now_epoch="$(date +%s 2>/dev/null)"

  case "$now_epoch" in
    ''|*[!0-9]*)
      return 1
      ;;
  esac

  if [ "$now_epoch" -lt "$last_probe_epoch" ]; then
    return 1
  fi

  probe_age_seconds=$((now_epoch - last_probe_epoch))
  [ "$probe_age_seconds" -lt "$probe_cooldown_seconds" ]
}

audio_silence_timed_out() {
  last_audio_age_seconds=""
  last_audio_epoch="$(read_last_audio_epoch)" || return 1
  now_epoch="$(date +%s 2>/dev/null)"

  case "$now_epoch" in
    ''|*[!0-9]*)
      return 1
      ;;
  esac

  if [ "$now_epoch" -lt "$last_audio_epoch" ]; then
    return 1
  fi

  last_audio_age_seconds=$((now_epoch - last_audio_epoch))
  [ "$last_audio_age_seconds" -ge "$AUDIO_SILENCE_TIMEOUT_SECONDS" ]
}

spotify_detected() {
  spotify_detected_reason="none"
  if [ "$source_bundle_id" = "com.spotify.client" ] || [ "$source_name" = "Spotify" ]; then
    spotify_detected_reason="player_state"
    return 0
  fi

  if "$PGREP_BIN" -x Spotify >/dev/null 2>&1; then
    spotify_detected_reason="pgrep"
    return 0
  fi

  return 1
}

run_player_state() {
  if debug_enabled; then
    "$AUDIO_PLAYER_STATE_BIN" 2>>"$AUDIO_VIZ_MANAGER_LOG"
  else
    "$AUDIO_PLAYER_STATE_BIN" 2>/dev/null
  fi
}

run_audio_probe() {
  if debug_enabled; then
    "$AUDIO_VIZ_BIN" --probe "$AUDIO_VIZ_PROBE_DURATION_MS" 2>>"$AUDIO_VIZ_MANAGER_LOG"
  else
    "$AUDIO_VIZ_BIN" --probe "$AUDIO_VIZ_PROBE_DURATION_MS" 2>/dev/null
  fi
}

audio_probe_detected() {
  probe_cooldown_seconds="$1"
  allow_missing_probe="$2"

  if audio_probe_on_cooldown "$probe_cooldown_seconds" "$allow_missing_probe"; then
    log_debug "probe skipped due to cooldown probe_age_seconds=${probe_age_seconds:-unknown} cooldown=$probe_cooldown_seconds allow_missing=$allow_missing_probe sender=${SENDER:-<empty>}"
    return 1
  fi

  write_last_probe_epoch >/dev/null 2>&1
  probe_result="$(run_audio_probe)" || probe_result='{"audio_detected":false}'
  probe_audio_detected="$(printf '%s' "$probe_result" | "$JQ_BIN" -r '.audio_detected // false' 2>/dev/null)"
  log_debug "probe raw_json=$probe_result audio_detected=$probe_audio_detected duration_ms=$AUDIO_VIZ_PROBE_DURATION_MS"
  [ "$probe_audio_detected" = "true" ]
}

if [ ! -x "$AUDIO_VIZ_BIN" ] || [ ! -x "$AUDIO_PLAYER_STATE_BIN" ] || [ ! -x "$JQ_BIN" ]; then
  log_debug "missing dependency audio_viz_bin=$AUDIO_VIZ_BIN audio_player_state_bin=$AUDIO_PLAYER_STATE_BIN jq_bin=$JQ_BIN"
  stop_visualizer
  hide_widget
  exit 0
fi

maintain_audio_logs

player_state="$(run_player_state)" || player_state='{"active":false,"playing":false}'
active="$(printf '%s' "$player_state" | "$JQ_BIN" -r '.active // false' 2>/dev/null)"
playing="$(printf '%s' "$player_state" | "$JQ_BIN" -r '.playing // false' 2>/dev/null)"
source_bundle_id="$(printf '%s' "$player_state" | "$JQ_BIN" -r '.source_bundle_id // empty' 2>/dev/null)"
source_name="$(printf '%s' "$player_state" | "$JQ_BIN" -r '.source_name // empty' 2>/dev/null)"
item_title="$(printf '%s' "$player_state" | "$JQ_BIN" -r '.item_title // empty' 2>/dev/null)"
session_fingerprint="${active}|${playing}|${source_bundle_id}|${source_name}|${item_title}"
log_debug "state raw_json=$player_state active=$active playing=$playing source_bundle_id=${source_bundle_id:-<empty>} source_name=${source_name:-<empty>} item_title=${item_title:-<empty>} session_fingerprint=$session_fingerprint"

if [ "$active" = "true" ]; then
  if spotify_detected; then
    clear_suppressed_session

    if [ "$playing" = "true" ]; then
      # Silence while Spotify reports "playing" is normal (paused, quiet
      # passages, track gaps) and must NOT trigger a restart -- restarting on
      # every silent tick is what leaked overlapping tap-holding processes and
      # ran coreaudiod away. start_visualizer is idempotent (it no-ops when one
      # is already running), and the binary self-heals a genuinely broken tap.
      log_debug "decision=active_playing_spotify show_widget start_visualizer reason=$spotify_detected_reason"
      show_widget
      start_visualizer
    else
      log_debug "decision=active_not_playing_spotify keep_visible reason=$spotify_detected_reason"
      stop_visualizer
      show_widget
    fi
  elif [ "$playing" = "true" ]; then
    if session_is_suppressed && ! visualizer_running; then
      probe_cooldown_seconds="$AUDIO_VIZ_IDLE_PROBE_COOLDOWN_SECONDS"
      allow_missing_probe=0

      if probe_triggered_by_event; then
        probe_cooldown_seconds="$AUDIO_VIZ_PROBE_COOLDOWN_SECONDS"
        allow_missing_probe=1
      fi

      if audio_probe_detected "$probe_cooldown_seconds" "$allow_missing_probe"; then
        clear_suppressed_session
        log_debug "decision=active_playing_non_spotify_restart_after_probe session_fingerprint=$session_fingerprint"
        show_widget
        start_visualizer
      else
        log_debug "decision=active_playing_non_spotify_keep_hidden_suppressed session_fingerprint=$session_fingerprint"
        hide_widget
      fi
    elif visualizer_running && audio_silence_timed_out; then
      log_debug "decision=active_playing_non_spotify_hide_on_silence last_audio_age_seconds=${last_audio_age_seconds:-unknown} timeout=$AUDIO_SILENCE_TIMEOUT_SECONDS"
      write_suppressed_session
      stop_visualizer
      hide_widget
    else
      clear_suppressed_session
      log_debug "decision=active_playing_non_spotify show_widget start_visualizer last_audio_age_seconds=${last_audio_age_seconds:-unknown} timeout=$AUDIO_SILENCE_TIMEOUT_SECONDS"
      show_widget
      start_visualizer
    fi
  else
    stop_visualizer

    if audio_silence_timed_out; then
      log_debug "decision=active_not_playing_non_spotify_hide last_audio_age_seconds=${last_audio_age_seconds:-unknown} timeout=$AUDIO_SILENCE_TIMEOUT_SECONDS"
      hide_widget
    else
      clear_suppressed_session
      log_debug "decision=active_not_playing_non_spotify_keep_visible last_audio_age_seconds=${last_audio_age_seconds:-unknown} timeout=$AUDIO_SILENCE_TIMEOUT_SECONDS"
      show_widget
    fi
  fi
else
  clear_suppressed_session
  log_debug "decision=inactive hide_widget stop_visualizer"
  stop_visualizer
  hide_widget
fi
