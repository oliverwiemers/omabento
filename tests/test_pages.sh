#!/bin/bash

# Works one tool's page by keyboard and pointer, through dev/look, as
# tests/pages/<name>.json says. <name>.calls, when there is one, is what it
# should have asked of the desktop, and <name>/ the files it starts from.
# What would delete works on the answers in dev/fixtures, never on this system.
# Nothing it leaves behind may be open to other users of the computer.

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
LOOK_KEEP=1 dev/look --out "$work" --language en --script "tests/pages/$name.json" >"$work/log" 2>&1
status=$?
cat "$work/log"
((status == 0)) || exit 1
# Written by hand there, as an editor would. It is closed at the next start.
[[ $name != files ]] || chmod 600 "$work/home/config/omabento/snippets.json"
# Everything it wrote, and what it still did while the shell went away.
open=$(
  cd "$work/home" || exit
  find {config,data,state}/omabento \( -type f -o -type d \) -perm /077 -printf '%m %p\n'
  find config/espanso -type f -perm /077 -printf '%m %p\n' 2>/dev/null
)
if [[ -n $open ]]; then
  echo "open to others:"
  echo "$open"
  exit 1
fi
# What was typed right before the shell went away.
if [[ $name == notes ]] && ! grep -rqx 'Last words' "$work/home/data/omabento/notes"; then
  echo "the last note is lost"
  exit 1
fi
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
