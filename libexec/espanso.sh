#!/bin/bash

# espanso types out what an abbreviation stands for. It is a program of its
# own, and stays one: this only asks how it is, and starts it when told to.
#
#   espanso.sh status   {"state": "missing|stopped|running", "layout": "de",
#                       "layoutSet": false} - the keyboard's layout, and
#                       whether espanso's settings name one
#   espanso.sh start    now and at every login

set -uo pipefail
config=${XDG_CONFIG_HOME:-$HOME/.config}/espanso/config/default.yml

case ${1:-} in
status)
  state=missing
  if command -v espanso >/dev/null; then
    state=stopped
    timeout 5s espanso status >/dev/null 2>&1 && state=running
  fi
  layout=$(hyprctl getoption input:kb_layout -j 2>/dev/null | jq -r '.str // ""' 2>/dev/null)
  set=false
  grep -qsE '^[[:space:]]*keyboard_layout[[:space:]]*:' "$config" && set=true
  jq -cn --arg state "$state" --arg layout "${layout%%,*}" --argjson set "$set" '{state: $state, layout: $layout, layoutSet: $set}'
  ;;
start)
  timeout 20s espanso service register || exit
  timeout 20s espanso start
  ;;
*)
  sed -n '3,11s/^# \?//p' "$0" >&2
  exit 2
  ;;
esac
