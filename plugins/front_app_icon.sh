#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_MAP_FILE="${FRONT_APP_ICON_DEFAULT_MAP_FILE:-$SCRIPT_DIR/front_app_icon_map.conf}"
LEARNED_MAP_FILE="${FRONT_APP_ICON_LEARNED_MAP_FILE:-$SCRIPT_DIR/front_app_icon_map.local.conf}"
CACHE_FILE="${FRONT_APP_ICON_CACHE_FILE:-/tmp/sketchybar_front_app_icon.cache}"
LOCK_DIR="${FRONT_APP_ICON_LOCK_DIR:-/tmp/sketchybar_front_app_icon.lock}"
SKETCHYBAR_BIN="${SKETCHYBAR_BIN:-sketchybar}"
AEROSPACE_BIN="${AEROSPACE_BIN:-aerospace}"

ICON_POOL=(
  "⊘" "▣" "◉" "⌘" "⇄" "◑" "⌁" "◒" "♬" "❄"
  "◈" "◌" "▭" "✸" "⚔" "☲" "✦" "⚙" "⇆" "✧"
  "✚" "✳" "⚡" "⚛" "☾" "✺" "◆" "⚓" "☴" "◓"
  "♥" "◍" "♪" "✎" "◎" "✐" "≣" "✹" "✣" "¤"
  "▷" "⌬" "∿" "≈" "⇉" "▦" "✉" "▶" "◫" "¶"
  "⇌" "✶" "♩" "▤" "◷" "⚜" "▧" "❖" "☶" "☁"
  "▥" "≡" "✂" "✤" "◔" "□" "◐" "♫" "▩" "❀"
  "✱" "☵" "∑" "☼" "⚑" "☱" "△" "☰" "◇" "⌨"
  "⊞" "⚒" "☳" "●" "✷" "○" "▲" "▼" "▽" "◀"
  "◁" "■" "✇" "✻" "✼" "✽" "✾" "❈" "❉" "❊"
  "❋" "♠" "♣" "♦" "☷" "⚘" "✜" "✥" "✲" "❂"
  "❃" "❅" "❆"
)

trim() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
}

normalize_app_name() {
  trim "$1" \
    | tr '[:upper:]' '[:lower:]' \
    | sed 's/\.app$//; s/[[:space:]]\+/ /g'
}

ensure_learned_map() {
  if [ ! -f "$LEARNED_MAP_FILE" ]; then
    {
      printf '%s\n' "# Learned front-app symbol mappings."
      printf '%s\n' "# Format: normalized-app-name|symbol|Display Name"
    } > "$LEARNED_MAP_FILE"
  fi
}

lookup_icon_in_file() {
  local file="$1"
  local target="$2"
  local key icon display_name

  [ -r "$file" ] || return 1

  while IFS='|' read -r key icon display_name; do
    [ -n "$key" ] || continue
    case "$key" in
      \#*) continue ;;
    esac

    if [ "$key" = "$target" ]; then
      printf '%s' "$icon"
      return 0
    fi
  done < "$file"

  return 1
}

lookup_icon() {
  local target="$1"
  lookup_icon_in_file "$LEARNED_MAP_FILE" "$target" && return 0
  lookup_icon_in_file "$DEFAULT_MAP_FILE" "$target"
}

collect_used_icons() {
  local file key icon display_name

  for file in "$DEFAULT_MAP_FILE" "$LEARNED_MAP_FILE"; do
    [ -r "$file" ] || continue

    while IFS='|' read -r key icon display_name; do
      [ -n "$key" ] || continue
      case "$key" in
        \#*) continue ;;
      esac

      [ -n "$icon" ] && printf '%s\n' "$icon"
    done < "$file"
  done
}

pick_random_unused_icon() {
  local used_icons icon
  local unused_icons=()

  used_icons="$(collect_used_icons | tr '\n' ' ')"

  for icon in "${ICON_POOL[@]}"; do
    case " $used_icons " in
      *" $icon "*) ;;
      *) unused_icons+=("$icon") ;;
    esac
  done

  if [ "${#unused_icons[@]}" -eq 0 ]; then
    printf '%s' "?"
    return 0
  fi

  printf '%s' "${unused_icons[RANDOM % ${#unused_icons[@]}]}"
}

remember_icon() {
  local normalized_name="$1"
  local icon="$2"
  local display_name="$3"

  printf '%s|%s|%s\n' "$normalized_name" "$icon" "$display_name" >> "$LEARNED_MAP_FILE"
}

cache_state() {
  local app_name="$1"
  local icon="$2"

  {
    printf 'LAST_APP=%q\n' "$app_name"
    printf 'LAST_ICON=%q\n' "$icon"
  } > "$CACHE_FILE"
}

load_cached_icon() {
  [ -r "$CACHE_FILE" ] || return 1
  # shellcheck disable=SC1090
  . "$CACHE_FILE"
  [ -n "$LAST_ICON" ] || return 1
  printf '%s' "$LAST_ICON"
}

resolve_app_name() {
  local app_name=""

  if [ "$SENDER" = "front_app_switched" ] && [ -n "$INFO" ]; then
    app_name="$(trim "$INFO")"
  fi

  if [ -z "$app_name" ] && command -v "$AEROSPACE_BIN" >/dev/null 2>&1; then
    app_name="$("$AEROSPACE_BIN" list-windows --focused --format '%{app-name}' 2>/dev/null | head -n 1)"
    app_name="$(trim "$app_name")"
  fi

  printf '%s' "$app_name"
}

acquire_lock() {
  local attempts=0

  while ! mkdir "$LOCK_DIR" 2>/dev/null; do
    attempts=$((attempts + 1))
    [ "$attempts" -ge 50 ] && return 1
    sleep 0.02
  done

  trap 'rmdir "$LOCK_DIR" 2>/dev/null' EXIT
}

main() {
  local app_name normalized_name icon

  ensure_learned_map

  app_name="$(resolve_app_name)"

  if [ -z "$app_name" ]; then
    if [ "$SENDER" = "system_woke" ]; then
      icon="$(load_cached_icon)" || exit 0
      "$SKETCHYBAR_BIN" --set "$NAME" icon="$icon" label=""
    fi
    exit 0
  fi

  normalized_name="$(normalize_app_name "$app_name")"
  [ -n "$normalized_name" ] || exit 0

  if ! acquire_lock; then
    exit 0
  fi

  icon="$(lookup_icon "$normalized_name")"

  if [ -z "$icon" ]; then
    icon="$(pick_random_unused_icon)"
    remember_icon "$normalized_name" "$icon" "$app_name"
  fi

  cache_state "$app_name" "$icon"
  "$SKETCHYBAR_BIN" --set "$NAME" icon="$icon" label=""
}

main "$@"
