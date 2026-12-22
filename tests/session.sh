#!/bin/bash

# A desktop of its own for a test, away from the one in use: a sway that draws
# nowhere, with as much of Omarchy's shell as Omabento needs, a mouse, and a
# home of its own. For the tests to source, with $part and $pictures set.

cd "$(dirname "$0")/.." || exit 1
here=$PWD
: "${part:?}" "${pictures=}"
omarchy=${OMARCHY_PATH:-/usr/share/omarchy}
work=$(mktemp -d)
mkdir -m 700 "$work/run"
trap 'exec 7>&-; kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; fusermount3 -uz "$work/run/doc" 2>/dev/null; rm -rf "$work"' EXIT

mkdir -p "$work/shell" "$work/bus" "$work/bin" "$work/home/"{config,data,state,cache,files}
for item in "$omarchy"/shell/*; do
  [[ $(basename "$item") == shell.qml ]] || ln -s "$item" "$work/shell/"
done
sed "s#OMABENTO#file://$here#" tests/drag/shell.qml >"$work/shell/shell.qml"
ln -s "$HOME/.config/omarchy" "$work/home/config/omarchy"
# Hyprland has these windows, and writes down the rest.
cat >"$work/bin/hyprctl" <<SH
#!/bin/bash
case "\$*" in
"-j clients") exec cat "$here/tests/pages/windows/system/clients.json" ;;
"-j cursorpos") exec tail -n1 "$work/pointer" ;;
esac
echo "\$*" >>"$work/calls"
SH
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
  tail -n ${LOG_LINES:-25} "$work"/{shell,window,pointer}.log 2>/dev/null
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

state() { grep -a STATE "$work/shell.log" | tail -n1 | sed 's/.*STATE //'; }
state_is() { [[ $(state | jq -c "$1") == "$2" ]]; }
steps=0
echo '{"x":0,"y":0}' >"$work/pointer"
point() {
  [[ $1 != +([0-9]),+([0-9]) ]] || echo "{\"x\":${1%,*},\"y\":${1#*,}}" >"$work/pointer"
  echo "$1" >&7
  ((++steps))
  pointed() { [[ $(grep -c . "$work/pointer.log") -ge $steps ]]; }
  until_ok 80 pointed || fail "the pointer is stuck at $1"
}

# What an Omabento without faults never logs.
tidy() {
  if grep -aE 'WARN scene|ERROR' "$work/shell.log" | grep -vE '@Ui/|connect pipewire' | grep .; then fail "no warnings"; fi
}
