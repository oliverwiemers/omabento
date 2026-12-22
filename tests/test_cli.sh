#!/bin/bash

# bin/omabento against a stand-in for omarchy-shell that prints what it is
# called with, or answers as told.

cd "$(dirname "$0")/.." || exit 1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat >"$work/omarchy-shell" <<'SH'
#!/bin/bash
printf '%s|' "$@" >>"$ASKED"
[[ -z ${REFUSE:-} ]] || { echo "$REFUSE" >&2; exit 1; }
printf '%s\n' "${ANSWER:-ok}"
SH
chmod +x "$work/omarchy-shell"
export PATH=$work:$PATH ASKED=$work/asked
failed=0

# check "<asked>" <exit> "<output>" args...
check() {
  local asked=$1 code=$2 output=$3 got status
  shift 3
  : >"$ASKED"
  got=$(bin/omabento "$@" 2>&1 </dev/null)
  status=$?
  if [[ $(<"$ASKED") != "$asked" || $status != "$code" || ( $output != "*" && $got != "$output" ) ]]; then
    printf 'not ok: omabento %s\n  asked %s, exit %s, printed %s\n' "$*" "$(<"$ASKED")" "$status" "$got"
    failed=1
  fi
}

check "omabento|open|home|" 0 ""
check "omabento|open|notes|" 0 "" open notes
check "omabento|toggle|home|" 0 "" toggle
check "omabento|close|" 0 "" close
check "omabento|timer|status|-|" 0 "ok" timer
check "omabento|timer|start|10 Tea time|" 0 "ok" timer 10 Tea time
check "omabento|timer|pomodoro|-|" 0 "ok" timer pomodoro
check "" 2 "*" timer stop now
check "omabento|note|two words|" 0 "" note two words
check "" 1 "omabento: nothing to note" note
check "omabento|clean|https://example.org/|" 0 "ok" clean https://example.org/
check "omabento|cleanClipboard|" 0 "" clean
check "omabento|open|snippets|" 0 "" snippet
check "omabento|snippet|my mail|" 0 "" snippet my mail
check "omabento|shelf|toggle|-|" 0 "" shelf
check "omabento|shelf|clear|-|" 0 "" shelf clear
check "omabento|shelf|add|[\"$PWD/LICENSE\",\"$PWD/tests\"]|" 0 "" shelf add LICENSE ./tests/
check "" 1 "omabento: no such file: nothing here" shelf add LICENSE "nothing here"
check "" 2 "*" shelf add
check "" 2 "*" shelf nonsense
ANSWER='["/a b","https://example.org/"]' check "omabento|shelf|list|-|" 0 $'/a b\nhttps://example.org/' shelf list
check "omabento|act|radial|" 0 "" run radial
check "omabento|act|press:CTRL + C|" 0 "" run press:CTRL + C
check "" 2 "*" run
ANSWER='[{"id":"lock","name":"Lock the screen"}]' check "omabento|actions|" 0 $'lock\tLock the screen' actions
check "omabento|setTool|ports|false|" 0 "" disable ports
check "" 2 "*" enable
check "" 2 "*" nonsense
check "" 0 "Omabento $(jq -r .version manifest.json)" --version

ANSWER="error: no such page" check "omabento|open|x|" 1 "omabento: no such page" open x
ANSWER='[{"id":"timer","name":"Timer","enabled":true},{"id":"ports","name":"Ports","enabled":false}]' \
  check "omabento|tools|" 0 $'on\ttimer\tTimer\noff\tports\tPorts' tools
REFUSE="Target not found." check "omabento|open|home|" 1 "omabento: not running. Is the plugin on? omarchy plugin list" open
REFUSE="omarchy-shell is not running" check "omabento|tools|" 1 "omabento: omarchy-shell is not running" tools

((failed)) || echo "omabento: all as expected"
exit $failed
