#!/usr/bin/env bash
# $INFO carries the app name on front_app_switched. It's empty on a plain
# --update (startup), so ask AeroSpace which window has focus instead.

source "$CONFIG_DIR/plugins/hover.sh"
source "$CONFIG_DIR/plugins/icon_map.sh"

APP="$INFO"
if [ -z "$APP" ]; then
  APP=$(/opt/homebrew/bin/aerospace list-windows --focused --format '%{app-name}' 2>/dev/null | head -1)
fi
[ -z "$APP" ] && exit 0

__icon_map "$APP"

LABEL="$APP"
# Brave appends the profile to window titles ("Page - Brave - Personal";
# separator is an ASCII hyphen, older builds used an en dash)
# once more than one profile exists. Show it next to the app name.
if [ "$APP" = "Brave Browser" ]; then
  TITLE=$(/opt/homebrew/bin/aerospace list-windows --focused --format '%{window-title}' 2>/dev/null | head -1)
  PROFILE=$(printf '%s' "$TITLE" | sed -E -n 's/.* - Brave (-|–) (.*)$/\2/p')
  [ -n "$PROFILE" ] && LABEL="$APP · $PROFILE"
fi

sketchybar --set "$NAME" icon="$icon_result" label="$LABEL"
