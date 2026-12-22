#!/bin/bash

# libexec/bluetooth-sleep.sh with stand-ins for the bus, the adapter and the
# lock that holds sleep up. This computer stays awake, and so does its radio.

cd "$(dirname "$0")/.." || exit 1
work=$(mktemp -d)
trap 'exec 7>&-; kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; rm -rf "$work"' EXIT
mkdir "$work/bin" "$work/run"
stand_in() { { echo '#!/bin/bash'; cat; } >"$work/bin/$1"; chmod +x "$work/bin/$1"; }
stand_in gdbus <<<'exec cat "$WORK/signals"'
stand_in bluetoothctl <<'SH'
case $1 in
show) echo "	Powered: $(<"$WORK/adapter")" ;;
power) [[ $2 == on ]] && echo yes >"$WORK/adapter" || echo no >"$WORK/adapter"; echo "power $2" >>"$WORK/calls" ;;
esac
SH
stand_in systemd-inhibit <<'SH'
trap 'echo free >"$WORK/lock"' EXIT
trap exit TERM
echo held >"$WORK/lock"
sleep 30 &
wait
SH
export PATH=$work/bin:$PATH WORK=$work XDG_RUNTIME_DIR=$work/run
mkfifo "$work/signals"
echo yes >"$work/adapter"
: >"$work/calls"

failed=0
expect() {
  local left=40
  until [[ $(<"$work/adapter") == "$2" && $(cat "$work/lock" 2>/dev/null) == "$3" && $(paste -sd, "$work/calls") == "$4" ]]; do
    ((left-- > 0)) || {
      printf 'not ok: %s\n  adapter %s, lock %s, calls %s\n' "$1" "$(<"$work/adapter")" "$(cat "$work/lock")" "$(paste -sd, "$work/calls")"
      failed=1
      return
    }
    sleep 0.05
  done
}
signal() { echo "/org/freedesktop/login1: org.freedesktop.login1.Manager.PrepareForSleep ($1,)" >&7; }
start() { bash libexec/bluetooth-sleep.sh & script=$!; exec 7>"$work/signals"; }

start
expect "at first, only sleep is held up" yes held ""
echo "/org/freedesktop/login1: org.freedesktop.login1.Manager.SessionNew ('3', objectpath '/x')" >&7
signal true
expect "off before sleep, which may then go on" no free "power off"
signal false
expect "on again afterwards" yes held "power off,power on"

echo no >"$work/adapter"
: >"$work/calls"
signal true
expect "what is off isn't touched" no free ""
signal false
expect "nor switched on" no held ""

echo yes >"$work/adapter"
signal true
expect "off once more" no free "power off"
kill "$script"
wait "$script" 2>/dev/null
expect "ended while asleep, it leaves Bluetooth on" yes free "power off,power on"
[[ -z $(ls "$work/run") ]] || { echo "not ok: something is left in the runtime folder"; failed=1; }

((failed)) || echo "bluetooth: all as expected"
exit $failed
