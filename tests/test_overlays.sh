#!/bin/bash

# Works what Omabento lays over the whole screen, with a mouse and a keyboard
# of its own; see tests/session.sh.
#
#   tests/test_overlays.sh radial|switcher|wipe [folder for pictures]
#
# Needs Omarchy, sway, foot and wtype.

part=${1:?which part: radial, switcher or wipe}
pictures=${2:-}
# shellcheck source=tests/session.sh
source "$(dirname "$0")/session.sh"

# A keyboard that stays, or there would be none when an overlay asks for it.
wtype -s 45000 &
foot --config=/dev/null sh -c "stty -echo; exec cat >'$work/typed'" >"$work/window.log" 2>&1 &
act() { quickshell -p "$work/shell" ipc call omabento act "$1" >>"$work/window.log" 2>&1 || fail "the shell takes $1"; }
called() { grep -qF -- "$1" "$work/calls" 2>/dev/null; }
typed_is() { [[ $(<"$work/typed") == "$1" ]]; }

until_ok 100 state_is .items '[]' || fail "the shell didn't start"
until_ok 50 test -e "$work/typed" || fail "there is no window to type in"
sleep 0.7
point 640,500
wtype "one" -k Return
until_ok 30 typed_is one || fail "a window has the keyboard"

case $part in
radial)
  quickshell -p "$work/shell" ipc call omabento setTool shelf true >/dev/null
  act radial
  until_ok 30 state_is .radial true || fail "the ring opens"
  sleep 0.4
  # Places are clockwise from the top: the third is to the right.
  point 700,500
  until_ok 30 state_is .aim 2 || fail "to the right is the third"
  picture aimed
  point 560,560
  until_ok 30 state_is .aim 5 || fail "down to the left is the sixth"
  point click
  until_ok 30 state_is .radial false || fail "a click picks it, and the ring is gone"
  until_ok 30 called "hl.dsp.window.float" || fail "and it does what it says"

  # In a corner it moves in as far as it has to.
  point 3,717
  act radial
  until_ok 30 state_is .radial true || fail "it opens again"
  sleep 0.4
  picture corner
  state_is .aim -1 || fail "and nothing is picked before the pointer moves"
  wtype -k 9 -k Escape
  until_ok 30 state_is .radial false || fail "Escape closes it"
  act radial
  until_ok 30 state_is .radial true || fail "and again"
  sleep 0.4
  wtype -k 4
  until_ok 30 state_is .switcher true || fail "a digit picks as well"
  wtype -k Escape
  ;;
switcher)
  act switcher
  until_ok 30 state_is .switcher true || fail "the windows show up"
  state_is .index 1 || fail "the one before is up first"
  sleep 0.4
  picture first
  wtype -k Tab
  until_ok 30 state_is .index 2 || fail "Tab goes on"
  wtype -M shift -k Tab -k Tab -m shift
  until_ok 30 state_is .index 0 || fail "with Shift, back"
  wtype -k Left
  until_ok 30 state_is .index 3 || fail "around the end"
  wtype -k Return
  until_ok 30 state_is .switcher false || fail "Enter picks it"
  until_ok 30 called 'hl.dsp.window.move({ workspace = tostring(here.id), window = "address:0x4" })' || fail "a minimized one comes back"
  act switcher
  until_ok 30 state_is .switcher true || fail "once more"
  sleep 0.4
  wtype -k Delete
  until_ok 30 called 'hl.dsp.window.close({ window = "address:0x2" })' || fail "Delete closes one"
  point 20,700
  point click
  until_ok 30 state_is .switcher false || fail "a click beside them picks none"
  ;;
wipe)
  act wipe
  until_ok 30 state_is .wipe true || fail "it starts"
  sleep 0.4
  picture dark
  wtype "wiping" -k Return
  point 300,300
  point click
  # A cloth holds other keys, too, and lets go of Escape too soon.
  wtype -P a -P Escape -s 1900 -p Escape -p a
  wtype -P Escape -s 500 -p Escape
  state_is .wipe true || fail "nothing of that ends it"
  typed_is one || fail "and none of it arrives anywhere"
  wtype -P Escape -s 1900 -p Escape
  until_ok 10 state_is .wipe false || fail "Escape, held alone, does"
  ;;
esac

sleep 0.3
wtype "two" -k Return
until_ok 30 typed_is $'one\ntwo' || fail "the window has the keyboard again"
tidy
echo "overlays, $part: all as expected"
