#!/bin/bash

# The omabento command, where a terminal finds it: a link to bin/omabento in
# ~/.local/bin. Another program of that name is left alone, and so is a link
# that leads somewhere else.
#
#   command.sh status   {"state": "none|linked|taken", "path": "...",
#                       "found": true} - whether that folder is on the PATH
#   command.sh link
#   command.sh unlink

set -uo pipefail
own=$(dirname -- "$(realpath -s -- "$0")")/../bin/omabento
own=$(realpath -s -- "$own")
folder=${XDG_BIN_HOME:-$HOME/.local/bin}
link=$folder/omabento

state() {
  if [[ -L $link && $(realpath -m -- "$link") == "$(realpath -m -- "$own")" ]]; then
    echo linked
  elif [[ -L $link || -e $link ]]; then
    echo taken
  else
    echo none
  fi
}

case ${1:-} in
status)
  found=false
  [[ :$PATH: != *":$folder:"* ]] || found=true
  jq -cn --arg state "$(state)" --arg path "$link" --argjson found "$found" '{state: $state, path: $path, found: $found}'
  ;;
link)
  [[ $(state) != linked ]] || exit 0
  # Without -f, ln never takes the place of something.
  mkdir -p -- "$folder" && ln -sT -- "$own" "$link"
  ;;
unlink)
  [[ $(state) != linked ]] || rm -f -- "$link"
  ;;
*)
  sed -n '3,10s/^# \?//p' "$0" >&2
  exit 2
  ;;
esac
