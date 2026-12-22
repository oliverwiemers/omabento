#!/bin/bash

# libexec/capped.sh: everything a program prints, or nothing of it.

cd "$(dirname "$0")/.." || exit 1
failed=0
check() {
  local code=$1 expected=$2 got status
  shift 2
  got=$(bash libexec/capped.sh "$@" 2>&1)
  status=$?
  [[ $status == "$code" && $got == "$expected" ]] || {
    printf 'not ok: capped.sh %s\n  exit %s, printed %s\n' "$*" "$status" "${got:0:200}"
    failed=1
  }
}

check 0 "a  b" 100 echo "a  b"
check 0 "12345" 5 printf 12345
check 1 "" 4 printf 12345
# Bytes, not letters.
check 1 "" 4 printf ééé
check 0 "ab" 100 printf 'a\0b'
check 1 "" 1000 yes
check 3 "said why" 100 bash -c 'echo "said why"; echo noise >&2; exit 3'
check 127 "" 100 omabento-no-such-program

((failed)) || echo "capped: all as expected"
exit $failed
