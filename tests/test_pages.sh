#!/bin/bash

# Works one tool's page by keyboard and pointer, through dev/look, as
# tests/pages/<name>.json says. <name>.calls, when there is one, is what it
# should have asked of the desktop, and <name>/ the files it starts from.
# What would delete works on the answers in dev/fixtures, never on this system.

name=${1:?usage: tests/test_pages.sh NAME}
cd "$(dirname "$0")/.." || exit 1
work=$(mktemp -d)
if [[ $name == processes ]]; then
  bash -c 'exec -a omabento-probe sleep 60' &
  probe=$!
  disown
fi
trap 'rm -rf "$work"; [[ -z ${probe:-} ]] || kill "$probe" 2>/dev/null' EXIT

case $name in
cleanup | uninstall) export OMABENTO_FIXTURES=dev/fixtures ;;
*) [[ ! -d tests/pages/$name ]] || export OMABENTO_FIXTURES=tests/pages/$name ;;
esac
dev/look --out "$work" --language en --script "tests/pages/$name.json" >"$work/log" 2>&1
status=$?
cat "$work/log"
((status == 0)) || exit 1
[[ -f tests/pages/$name.calls ]] || exit 0
# What sets out together at first may arrive in any order; the rest may not.
case $name in
timer) together=2 ;; # the sound and the notification
audio) together=3 ;; # both lists of devices, and what tells of new ones
*) together=0 ;;
esac
sed -n 's/^LOOK_CALL //p' "$work/log" >"$work/made"
diff "tests/pages/$name.calls" <(
  head -n "$together" "$work/made" | LC_ALL=C sort
  tail -n "+$((together + 1))" "$work/made"
)
