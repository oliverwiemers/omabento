#!/bin/bash

# What is under way beside Omabento's icon in the bar, with a mouse of its own;
# see tests/session.sh.
#
#   tests/test_bar.sh [folder for pictures]
#
# Needs Omarchy, sway and python-gobject.

# shellcheck disable=SC2034 # for session.sh
part=bar pictures=${1:-}
# shellcheck source=tests/session.sh
source "$(dirname "$0")/session.sh"

ask() { quickshell -p "$work/shell" ipc call omabento "$@" >>"$work/window.log" 2>&1 || fail "the shell takes $*"; }
at() { echo "$(state | jq ".segments.$1"),15"; }

until_ok 100 state_is .items '[]' || fail "the shell didn't start"
state_is .segments '{}' || fail "nothing is beside the icon at first"

ask timer start "10 Tea"
until_ok 30 state_is '.segments|keys' '["timer"]' || fail "a timer is"
picture timer
point "$(at timer)"
point right
until_ok 30 state_is .timing false || fail "the right button pauses it"
point right
until_ok 30 state_is .timing true || fail "and lets it go on"
point click
until_ok 30 state_is '[.open,.page]' '[true,"timer"]' || fail "a click opens its page"
point click
until_ok 30 state_is .open false || fail "and closes it"
point "$(state | jq .icon),15"
point click
until_ok 30 state_is '[.open,.page]' '[true,"home"]' || fail "the icon opens the box"
point click
until_ok 30 state_is .open false || fail "and closes it"

mkdir -p "$work/home/config/omabento"
echo '{"music": {"bar": "song"}}' >"$work/home/config/omabento/config.json"
echo '[{"name": "one", "title": "First Light", "artist": "The Test Tones with a name so long that no bar has room for all of it", "length": 200}]' >"$work/players.json"
python3 dev/player.py "$work/players.json" "$work/calls" >>"$work/window.log" 2>&1 &
until_ok 50 state_is '.segments|keys' '["music","timer"]' || fail "and so is a song"
[[ $(state | jq -r .words) == "First Light · The Test Tones"* ]] || fail "with its name"
picture song
point "$(at music)"
point right
played() { [[ $(grep -c "^player one $1" "$work/calls" 2>/dev/null) == "$2" ]]; }
until_ok 30 played Pause 1 || fail "the right button pauses it"
sleep 0.3
state_is '.segments|keys' '["music","timer"]' || fail "and leaves it there to go on"
point right
until_ok 30 played Play 1 || fail "which it does"
point click
until_ok 30 state_is '[.open,.page]' '[true,"music"]' || fail "a click opens what is playing"
picture page
echo '{"music": {"bar": "level"}}' >"$work/home/config/omabento/config.json"
sleep 0.5
picture level

tidy
echo "bar: all as expected"
