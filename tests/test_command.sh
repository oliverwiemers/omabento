#!/bin/bash

# libexec/command.sh, which links the omabento command, in a home of its own.

cd "$(dirname "$0")/.." || exit 1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
unset XDG_BIN_HOME
export HOME=$work
link=$work/.local/bin/omabento
failed=0
check() {
  [[ $2 == "$3" ]] || { printf 'not ok: %s\n  expected %s, got %s\n' "$1" "$2" "$3"; failed=1; }
}
state() { bash libexec/command.sh status | jq -r .state; }

check "at first" none "$(state)"
[[ ! -e $work/.local ]] || { echo "not ok: asking made a folder"; failed=1; }
check "not on the PATH" false "$(PATH=/usr/bin bash libexec/command.sh status | jq .found)"
check "on the PATH" true "$(PATH=/usr/bin:$work/.local/bin bash libexec/command.sh status | jq .found)"

bash libexec/command.sh link || { echo "not ok: link failed"; failed=1; }
check "linked" linked "$(state)"
check "the link leads to the command" "$PWD/bin/omabento" "$(readlink "$link")"
# Its version and its help need no Omarchy.
mkdir "$work/few"
for tool in bash jq dirname realpath cat; do ln -s "$(type -P "$tool")" "$work/few/"; done
check "and runs" "Omabento $(jq -r .version manifest.json)" "$(PATH=$work/few "$link" --version)"
check "with help" "Usage: omabento [command]" "$(PATH=$work/few "$link" --help | head -1)"
check "and says what is missing" "omabento: omarchy-shell not found; Omabento needs Omarchy" "$(PATH=$work/few "$link" close 2>&1)"
bash libexec/command.sh link || { echo "not ok: linking twice failed"; failed=1; }
bash libexec/command.sh unlink
check "gone again" none "$(state)"

# By way of a link to the plugin's folder, as when it is worked on, the link
# goes where Omarchy keeps plugins, not to what is behind that.
ln -s "$PWD" "$work/plugin"
bash "$work/plugin/libexec/command.sh" link
check "a linked plugin" "$work/plugin/bin/omabento" "$(readlink "$link")"
check "is linked" linked "$(state)"
rm "$link"

for other in file elsewhere dangling folder; do
  case $other in
  file) echo mine >"$link" ;;
  elsewhere) ln -s /usr/bin/true "$link" ;;
  dangling) ln -s "$work/gone" "$link" ;;
  folder) mkdir "$link" ;;
  esac
  before=$(ls -ld "$link")
  check "$other" taken "$(state)"
  bash libexec/command.sh link 2>/dev/null && { echo "not ok: linked over $other"; failed=1; }
  bash libexec/command.sh unlink
  check "$other stays" "$before" "$(ls -ld "$link")"
  rm -rf "$link"
done

((failed)) || echo "command: all as expected"
exit $failed
