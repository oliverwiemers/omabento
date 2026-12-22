#!/bin/bash

# Bluetooth off while the computer sleeps, so nothing connects to it or wakes
# it, and on again afterwards. Runs for as long as that is wanted.
#
# The adapter is only powered down, not blocked as `omarchy bluetooth off`
# does: a block outlasts a reboot, and a machine that never woke up would come
# back without its keyboard. What was off stays off.

# A folder: making one never follows or overwrites what is there.
mark=${XDG_RUNTIME_DIR:?}/omabento-bluetooth-off
lock=""

powered() { timeout 2s bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; }

# While this runs, sleep waits (up to five seconds) for it to end.
hold() {
  systemd-inhibit --what=sleep --mode=delay --who=Omabento --why="Turning Bluetooth off" sleep infinity &
  lock=$!
}
release() {
  [[ -n $lock ]] || return
  # systemd-inhibit doesn't take its command along when it is told to end.
  pkill -P "$lock" 2>/dev/null
  kill "$lock" 2>/dev/null
  wait "$lock" 2>/dev/null
  lock=""
}

falling_asleep() {
  if powered; then
    mkdir -m 700 -- "$mark" 2>/dev/null
    timeout 3s bluetoothctl power off >/dev/null 2>&1
  fi
  release
}
awake() {
  [[ -n $lock ]] || hold
  rmdir -- "$mark" 2>/dev/null || return
  # The adapter may need a moment to come back itself.
  for _ in 1 2 3 4 5; do
    timeout 3s bluetoothctl power on >/dev/null 2>&1
    powered && return
    sleep 1
  done
}

stop() {
  trap - EXIT
  release
  kill "$signals" 2>/dev/null
  ! rmdir -- "$mark" 2>/dev/null || timeout 3s bluetoothctl power on >/dev/null 2>&1
  exit 0
}

coproc SLEEP {
  exec gdbus monitor --system --dest org.freedesktop.login1 --object-path /org/freedesktop/login1
}
signals=$SLEEP_PID
trap stop EXIT TERM INT HUP

# Left off by one that was ended while the computer slept.
awake
while IFS= read -r line <&"${SLEEP[0]}"; do
  case $line in
  *PrepareForSleep*true*) falling_asleep ;;
  *PrepareForSleep*false*) awake ;;
  esac
done
