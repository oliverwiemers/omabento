#!/bin/bash

# What a program prints, for the shell to read: all of it, or nothing when it is
# more than expected or takes too long. Window titles and the like are other
# people's words, and the shell would keep whatever comes.
#
#   capped.sh BYTES COMMAND [ARGUMENT...]

set -o pipefail
most=$1
shift
answer=$(timeout -k 2s 10s "$@" 2>/dev/null | head -c $((most + 1)) | tr -d '\0')
status=$?
LC_ALL=C
((${#answer} <= most)) || exit 1
printf '%s\n' "$answer"
exit "$status"
