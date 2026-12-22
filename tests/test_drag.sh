#!/bin/bash

# Drags files onto Omabento's icon, off the shelf and out of the panel, with a
# mouse of its own: in a sway that draws nowhere, away from the desktop in use.
#
#   tests/test_drag.sh icon|shelf|panel [folder for pictures of each step]
#
# Needs Omarchy, sway and xdg-document-portal, through which files travel.

part=${1:?which part: icon, shelf or panel}
pictures=${2:-}
# shellcheck source=tests/session.sh
source "$(dirname "$0")/session.sh"

mkdir "$work/window"
cp tests/drag/window.qml "$work/window/shell.qml"
echo one >"$work/home/files/one file.txt"
magick -size 80x80 gradient:orange-purple "$work/home/files/two.png" 2>/dev/null || echo two >"$work/home/files/two.png"
ONE="file://$work/home/files/one%20file.txt" TWO="file://$work/home/files/two.png" quickshell -p "$work/window" --no-color >"$work/window.log" 2>&1 &
taken() { grep -a TAKEN "$work/window.log" | tail -n1 | sed 's/.*TAKEN //'; }
taken_is() { [[ $(taken | jq -c "$1") == "$2" ]]; }

until_ok 100 state_is .items '[]' || fail "the shell didn't start"
sleep 0.7
icon=$(state | jq .icon),15
gives_one=200,300
gives_two=200,480
takes=400,400
# The shelf is at the right edge, in the middle of what the bar leaves.
shelf=1150,390
one=$(jq -cn --arg path "$work/home/files/one file.txt" '$path')
two=$(jq -cn --arg path "$work/home/files/two.png" '$path')

case $part in
icon)
  point "$gives_one:$icon"
  until_ok 30 state_is .items "[$one]" || fail "dropped on the icon, a file is on the shelf"
  state_is .shelf true || fail "and the shelf is on show"
  picture shelf
  point "$shelf:$takes"
  until_ok 30 taken_is '.[0]' "[\"file://$work/home/files/one file.txt\"]" || fail "dragged off the shelf, it arrives elsewhere"
  until_ok 30 state_is .items '[]' || fail "and is off the shelf"
  until_ok 50 state_is .shelf false || fail "which goes, being empty"
  ;;
shelf)
  # The icon opens the shelf on the way.
  point "$gives_two>$icon>$shelf"
  until_ok 30 state_is .items "[$one,$two]" || fail "dropped on the shelf, two files are on it"
  [[ ! -x /usr/bin/magick ]] || until_ok 30 state_is .drawn 1 || fail "and the picture has a preview"
  picture two
  point "1150,455:$takes"
  until_ok 30 taken_is '.[1]' "$(jq -cn --argjson a "$one" --argjson b "$two" '$a + "\n" + $b')" || fail "all of them go at once"
  until_ok 30 state_is .items '[]' || fail "and are off the shelf"
  ;;
panel)
  point "$gives_two:$icon"
  until_ok 30 state_is .items "[$one,$two]" || fail "dropped on the icon, two files are on the shelf"
  point click
  until_ok 30 state_is .page '"home"' || fail "a click on the icon opens the box"
  sleep 0.4
  point "$(state | jq .icon),190"
  point click
  until_ok 30 state_is .page '"shelf"' || fail "a click opens the shelf's page"
  sleep 0.4
  picture page
  point "$(state | jq .icon),150:150,650"
  sleep 0.5
  state_is .items "[$one,$two]" || fail "dropped on nothing, it stays"
  point "$(state | jq .icon),150:310,540"
  until_ok 30 state_is .items "[$two]" || fail "dragged out of the panel, it is off the shelf"
  until_ok 30 taken_is '.[1]' "$one" || fail "and has arrived"
  state_is .page '"shelf"' || fail "and the panel is still there"
  picture after
  ;;
esac

tidy
echo "drag, $part: all as expected"
