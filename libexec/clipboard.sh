#!/bin/bash

# Omabento's dealings with the clipboard. Text goes in on stdin rather than as
# an argument, where any user's ps could read it.
#
#   clipboard.sh read      the text on it, as {"text": ...}, with "files", a
#                          list of addresses, when files were copied
#   clipboard.sh watched   what wl-paste --watch runs: a line like read's for a
#                          copy that may be a web link, nothing for the rest
#   clipboard.sh write     put stdin on it
#   clipboard.sh write-files  put stdin on it, a list of addresses, as files
#   clipboard.sh replace   {"from", "to"} on stdin: put `to` on it, unless it
#                          no longer holds `from`
#   clipboard.sh paste     paste stdin into the focused window, then put back
#                          what was there

set -o pipefail
umask 077

LIMIT=8192
# What is put back after a paste; a picture can be large.
KEEP=100000000

# Everything wl-copy leaves running must let go of our output, or whoever
# reads that waits for as long as the copy is on offer.
copy() { wl-copy "$@" >/dev/null 2>&1; }
types() { timeout 2s wl-paste --list-types 2>/dev/null; }
is_secret() { grep -qx 'x-kde-passwordManagerHint' <<<"$1"; }
as_json() { jq -Rsc '{text: .}'; }

case ${1:-} in
read)
  offered=$(types) || offered=""
  if [[ -z $offered ]] || is_secret "$offered" || ! grep -qE '^text/|STRING$' <<<"$offered"; then
    echo '{"text":""}'
  else
    files=""
    ! grep -Fxq text/uri-list <<<"$offered" || files=$(timeout 2s wl-paste --no-newline --type text/uri-list 2>/dev/null | head -c 100000 | tr -d '\0\r')
    timeout 2s wl-paste --no-newline --type text 2>/dev/null | head -c 100000 | tr -d '\0' |
      jq -Rsc --rawfile files <(printf '%s' "$files") '{text: .} + if $files == "" then {} else {files: $files} end'
  fi
  ;;
watched)
  [[ ${CLIPBOARD_STATE:-data} == data ]] || exit 0
  text=$(head -c $((LIMIT + 1)) | tr -d '\0')
  shopt -s nocasematch
  [[ ${#text} -le $LIMIT && $text =~ ^[[:space:]]*https?://[^[:space:]]+[[:space:]]*$ ]] || exit 0
  offered=$(types) || exit 0
  if is_secret "$offered" || grep -q '^image/' <<<"$offered"; then exit 0; fi
  printf '%s' "$text" | as_json
  ;;
write)
  copy --type 'text/plain;charset=utf-8'
  ;;
write-files)
  copy --type text/uri-list
  ;;
replace)
  request=$(head -c 100000)
  from=$(jq -r '.from' <<<"$request") && to=$(jq -r '.to' <<<"$request") || exit 1
  [[ $(timeout 2s wl-paste --no-newline --type text 2>/dev/null | head -c $((LIMIT + 1)) | tr -d '\0') == "$from" ]] || exit 0
  printf '%s' "$to" | copy --type 'text/plain;charset=utf-8'
  ;;
paste)
  work=$(mktemp -d "${XDG_RUNTIME_DIR:?}/omabento.XXXXXX") || exit 1
  trap 'rm -rf -- "$work"' EXIT
  cat >"$work/text"

  # One kind of what is there now is kept, the richest that pastes alike.
  # A password stays gone: put back, it would lose the mark that keeps it out
  # of the clipboard history.
  offered=$(types) || offered=""
  kept=""
  if ! is_secret "$offered"; then
    for type in image/png image/jpeg text/uri-list 'text/plain;charset=utf-8' text/plain UTF8_STRING; do
      if grep -Fxq "$type" <<<"$offered"; then
        timeout 2s wl-paste --no-newline --type "$type" 2>/dev/null | head -c $((KEEP + 1)) >"$work/kept" && kept=$type
        (($(stat -c %s "$work/kept") <= KEEP)) || kept=""
        break
      fi
    done
  fi

  # Marked sensitive, a snippet passes through without joining the history.
  copy --sensitive --type 'text/plain;charset=utf-8' <"$work/text"
  sleep 0.15
  hyprctl dispatch 'o.universal_paste' >/dev/null 2>&1
  # Some programs only ask for the clipboard's content a moment later.
  sleep 0.6
  if [[ -n $kept ]]; then
    copy --type "$kept" <"$work/kept"
  else
    copy --clear
  fi
  ;;
*)
  echo "Usage: clipboard.sh read|watched|write|write-files|replace|paste" >&2
  exit 2
  ;;
esac
