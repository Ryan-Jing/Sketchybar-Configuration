#!/bin/sh

SKETCHYBAR_BIN="${SKETCHYBAR_BIN:-/opt/homebrew/bin/sketchybar}"
JQ_BIN="${JQ_BIN:-/opt/homebrew/bin/jq}"
STATE_FILE="${STATE_FILE:-/tmp/sketchybar_display_delta_state.sh}"
INTERNAL_ITEM_Y_DELTA="${INTERNAL_ITEM_Y_DELTA:-0}"
EXTERNAL_ITEM_Y_DELTA="${EXTERNAL_ITEM_Y_DELTA:-5}"
CLAMSHELL_ITEM_Y_DELTA="${CLAMSHELL_ITEM_Y_DELTA:-5}"

if [ ! -x "$SKETCHYBAR_BIN" ] || [ ! -x "$JQ_BIN" ]; then
  exit 0
fi

displays_json="$("$SKETCHYBAR_BIN" --query displays 2>/dev/null)" || exit 0
display_count="$(printf '%s' "$displays_json" | "$JQ_BIN" -r 'length // 0' 2>/dev/null)"

case "$display_count" in
  ''|*[!0-9]*)
    exit 0
    ;;
esac

# Detect clamshell mode: lid closed (AppleClamshellState = Yes) while at least
# one display is active. With the lid shut the internal panel is off, so every
# active display is external -> the external monitor is running solo.
clamshell_state="$(/usr/sbin/ioreg -r -k AppleClamshellState -d 4 2>/dev/null \
  | /usr/bin/sed -n 's/.*"AppleClamshellState" = \([A-Za-z]*\).*/\1/p' | head -1)"

if [ "$clamshell_state" = "Yes" ] && [ "$display_count" -ge 1 ]; then
  target_mode="clamshell"
  target_delta="$CLAMSHELL_ITEM_Y_DELTA"
elif [ "$display_count" -ge 2 ]; then
  target_mode="external"
  target_delta="$EXTERNAL_ITEM_Y_DELTA"
else
  target_mode="internal"
  target_delta="$INTERNAL_ITEM_Y_DELTA"
fi

current_mode=""
current_delta=""
if [ -r "$STATE_FILE" ]; then
  # shellcheck disable=SC1090
  . "$STATE_FILE"
  current_mode="${DISPLAY_MODE:-}"
  current_delta="${DISPLAY_ITEM_Y_DELTA:-}"
fi

if [ "$current_mode" = "$target_mode" ] && [ "$current_delta" = "$target_delta" ]; then
  exit 0
fi

tmp_file="$(mktemp "${STATE_FILE}.XXXXXX")" || exit 0
{
  printf 'DISPLAY_MODE=%s\n' "$target_mode"
  printf 'DISPLAY_ITEM_Y_DELTA=%s\n' "$target_delta"
} >"$tmp_file"
mv "$tmp_file" "$STATE_FILE"

"$SKETCHYBAR_BIN" --reload >/dev/null 2>&1
