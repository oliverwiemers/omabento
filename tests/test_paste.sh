#!/bin/bash

# libexec/clipboard.sh on a real clipboard, pasting into a real terminal: in a
# sway that draws nowhere, away from the desktop in use. Hyprland can't start
# without a screen, so a stand-in for hyprctl presses the keys.
# Needs foot, sway, wtype and wl-clipboard.

cd "$(dirname "$0")/.." || exit 1
script=$PWD/libexec/clipboard.sh
work=$(mktemp -d)
mkdir -m 700 "$work/run"
trap 'kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$work"' EXIT

# Omarchy's paste sends a terminal Ctrl+Shift+V; so does this one.
mkdir "$work/bin"
cat >"$work/bin/hyprctl" <<'SH'
#!/bin/bash
[[ $* == "dispatch o.universal_paste" ]] && exec wtype -M ctrl -M shift -k v
SH
chmod +x "$work/bin/hyprctl"
export PATH=$work/bin:$PATH

# Nothing of the session around it: no display, no bus, no variables set there.
unset DISPLAY WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE NOTIFY_SOCKET SWAYSOCK
export XDG_RUNTIME_DIR=$work/run DBUS_SESSION_BUS_ADDRESS="unix:path=$work/none"

# until_ok <tenths of a second> command...
until_ok() {
  local left=$1
  shift
  until "$@" >/dev/null 2>&1; do
    ((left-- > 0)) || return 1
    sleep 0.1
  done
}

echo 'xwayland disable' >"$work/sway.conf"
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 timeout 40 sway --config "$work/sway.conf" >"$work/sway.log" 2>&1 &
display() { find "$XDG_RUNTIME_DIR" -maxdepth 1 -name 'wayland-*' ! -name '*.lock' -printf '%f\n' | head -n1; }
started() { [[ -n $(display) ]]; }
fail() { tail -n 15 "$work"/*.log; echo "$1"; exit 1; }
until_ok 50 started || fail "the test session didn't start"
WAYLAND_DISPLAY=$(display)
SWAYSOCK=$(find "$XDG_RUNTIME_DIR" -name 'sway-ipc.*' -print -quit)
export WAYLAND_DISPLAY SWAYSOCK
# A window only takes keys once the session has a keyboard; this one stays.
wtype -s 30000 >/dev/null 2>&1 &

failed=0
is() {
  [[ $2 == "$3" ]] && return
  printf 'not ok: %s\n  expected %q\n  got      %q\n' "$1" "$3" "$2"
  failed=1
}
clipboard() { timeout 2 wl-paste --no-newline "$@" 2>/dev/null; }
run() { bash "$script" "$1"; }

# --- read, write, replace, watched ------------------------------------------

is "an empty clipboard" "$(run read)" '{"text":""}'
printf 'Zeile eins\nä "zwei" ' | run write
is "read gives back what was written" "$(run read | jq -r .text)" $'Zeile eins\nä "zwei" '
printf '{"from":"something else","to":"x"}' | run replace
is "replace leaves a newer copy alone" "$(clipboard)" $'Zeile eins\nä "zwei" '
printf 'https://a.example/?id=1&gclid=2' | run write
printf '{"from":"https://a.example/?id=1&gclid=2","to":"https://a.example/?id=1"}' | run replace
is "replace replaces" "$(clipboard)" "https://a.example/?id=1"
is "watched passes a link on" "$(clipboard | run watched | jq -r .text)" "https://a.example/?id=1"
is "watched ignores other text" "$(printf 'see https://a.example/' | run watched)" ""
printf 'file:///a%%20b\r\nfile:///c\r\n' | run write-files
is "files are copied as files" "$(clipboard --type text/uri-list)" $'file:///a%20b\r\nfile:///c\r'
is "and read as files" "$(run read | jq -r .files)" $'file:///a%20b\nfile:///c'
printf 'https://a.example/?token=secret' | wl-copy --sensitive
is "a password isn't read" "$(run read)" '{"text":""}'
is "watched ignores a password" "$(clipboard | run watched)" ""

# --- paste ------------------------------------------------------------------

cat >"$work/reader" <<SH
stty -icanon -echo
touch "$work/up"
timeout --foreground 12 cat >"$work/pasted"
SH
foot --config=/dev/null bash "$work/reader" >/dev/null 2>&1 &
focused() { [[ -e $work/up ]] && swaymsg -t get_tree | jq -e '.. | select(.app_id? == "foot" and .focused)'; }
until_ok 80 focused || fail "the terminal didn't open"

printf 'vorher' | run write
printf 'Grüße, <b> & "co" ' | run paste
is "the text arrives" "$(<"$work/pasted")" 'Grüße, <b> & "co" '
is "and the clipboard is as before" "$(clipboard)" "vorher"

printf '\x89PNG\r\n\x1a\nnot really' >"$work/picture"
wl-copy --type image/png <"$work/picture"
printf 'zwei' | run paste
is "the second text arrives" "$(<"$work/pasted")" 'Grüße, <b> & "co" zwei'
clipboard --type image/png >"$work/after"
cmp -s "$work/picture" "$work/after" || { echo "not ok: a picture isn't put back"; failed=1; }

printf 'geheim' | wl-copy --sensitive
printf 'drei' | run paste
is "the third text arrives" "$(<"$work/pasted")" 'Grüße, <b> & "co" zweidrei'
is "a password isn't put back" "$(clipboard)" ""

((failed)) || echo "clipboard: all as expected"
exit $failed
