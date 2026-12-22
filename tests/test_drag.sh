#!/bin/bash

# Drags files onto Omabento's icon, off the shelf and out of the panel, with a
# mouse of its own: in a sway that draws nowhere, away from the desktop in use.
#
#   tests/test_drag.sh icon|shelf|panel [folder for pictures of each step]
#
# Needs Omarchy, sway and xdg-document-portal, through which files travel.

cd "$(dirname "$0")/.." || exit 1
here=$PWD
part=${1:?which part: icon, shelf or panel}
pictures=${2:-}
omarchy=${OMARCHY_PATH:-/usr/share/omarchy}
work=$(mktemp -d)
mkdir -m 700 "$work/run"
trap 'exec 7>&-; kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; fusermount3 -uz "$work/run/doc" 2>/dev/null; rm -rf "$work"' EXIT

mkdir -p "$work/shell" "$work/bus" "$work/bin" "$work/home/"{config,data,state,cache,files}
for item in "$omarchy"/shell/*; do
  [[ $(basename "$item") == shell.qml ]] || ln -s "$item" "$work/shell/"
done
sed "s#OMABENTO#file://$here#" tests/drag/shell.qml >"$work/shell/shell.qml"
mkdir "$work/window"
cp tests/drag/window.qml "$work/window/shell.qml"
echo one >"$work/home/files/one file.txt"
magick -size 80x80 gradient:orange-purple "$work/home/files/two.png" 2>/dev/null || echo two >"$work/home/files/two.png"
ln -s "$HOME/.config/omarchy" "$work/home/config/omarchy"
printf '#!/bin/bash\n' >"$work/bin/hyprctl"
chmod +x "$work/bin/hyprctl"

# A bus that knows nothing but the portal files are passed through.
cat >"$work/bus/portal.service" <<'INI'
[D-BUS Service]
Name=org.freedesktop.portal.Documents
Exec=/usr/lib/xdg-document-portal
INI
cat >"$work/bus.conf" <<XML
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
  <type>session</type><listen>unix:path=$work/run/bus</listen><auth>EXTERNAL</auth><servicedir>$work/bus</servicedir>
  <policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy>
</busconfig>
XML

unset DISPLAY WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE NOTIFY_SOCKET SWAYSOCK QT_QPA_PLATFORMTHEME QT_STYLE_OVERRIDE
export PATH=$work/bin:$PATH XDG_RUNTIME_DIR=$work/run DBUS_SESSION_BUS_ADDRESS=unix:path=$work/run/bus PIPEWIRE_REMOTE=none
export XDG_CONFIG_HOME=$work/home/config XDG_DATA_HOME=$work/home/data XDG_STATE_HOME=$work/home/state XDG_CACHE_HOME=$work/home/cache

until_ok() {
  local left=$1
  shift
  until "$@" >/dev/null 2>&1; do
    ((left-- > 0)) || return 1
    sleep 0.1
  done
}
fail() {
  echo "not ok: $1"
  tail -n 25 "$work"/{shell,window,pointer}.log 2>/dev/null
  picture failed
  exit 1
}
# Once things have stopped moving.
picture() { [[ -z $pictures ]] || { sleep 0.4; grim "$pictures/$part-$1.png"; }; }

dbus-daemon --config-file="$work/bus.conf" --nofork >"$work/bus.log" 2>&1 &
cat >"$work/sway.conf" <<'CONF'
xwayland disable
output * resolution 1280x720
default_border none
for_window [title="other"] floating enable, move position 100 250
CONF
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 timeout 50 sway --config "$work/sway.conf" >"$work/sway.log" 2>&1 &
display() { find "$XDG_RUNTIME_DIR" -maxdepth 1 -name 'wayland-*' ! -name '*.lock' -printf '%f\n' | head -n1; }
started() { [[ -n $(display) && -S $work/run/bus ]]; }
until_ok 50 started || { tail "$work"/*.log; echo "the test session didn't start"; exit 1; }
WAYLAND_DISPLAY=$(display)
export WAYLAND_DISPLAY QT_QPA_PLATFORM=wayland

mkfifo "$work/steps"
python3 -I tests/drag/pointer.py <"$work/steps" >"$work/pointer.log" 2>&1 &
exec 7>"$work/steps"
quickshell -p "$work/shell" --no-color >"$work/shell.log" 2>&1 &
ONE="file://$work/home/files/one%20file.txt" TWO="file://$work/home/files/two.png" quickshell -p "$work/window" --no-color >"$work/window.log" 2>&1 &

state() { grep -a STATE "$work/shell.log" | tail -n1 | sed 's/.*STATE //'; }
state_is() { [[ $(state | jq -c "$1") == "$2" ]]; }
taken() { grep -a TAKEN "$work/window.log" | tail -n1 | sed 's/.*TAKEN //'; }
taken_is() { [[ $(taken | jq -c "$1") == "$2" ]]; }
steps=0
point() {
  echo "$1" >&7
  ((++steps))
  pointed() { [[ $(grep -c . "$work/pointer.log") -ge $steps ]]; }
  until_ok 80 pointed || fail "the pointer is stuck at $1"
}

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
  point "$(state | jq .icon),210"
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

if grep -aE 'WARN scene|ERROR' "$work/shell.log" | grep -vE '@Ui/|connect pipewire' | grep .; then fail "no warnings"; fi
echo "drag, $part: all as expected"
