#!/bin/bash

# Omarchy's own commands add, update and remove Omabento, out of a repository
# made of the files here, in a home of its own and with a stand-in for the shell.

cd "$(dirname "$0")/.." || exit 1
id=$(jq -r .id manifest.json)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/home" "$work/repository"
cat >"$work/bin/omarchy-shell" <<'SH'
#!/bin/bash
echo "$*" >>"$ASKED"
if [[ $2 == listPlugins ]]; then
  find "$HOME/.config/omarchy/plugins" -mindepth 2 -maxdepth 2 -name manifest.json -exec jq -s 'map({id, name, kinds, enabled: true})' {} +
else
  echo ok
fi
SH
chmod +x "$work/bin/omarchy-shell"
export HOME=$work/home ASKED=$work/asked PATH=$work/bin:$PATH GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.org GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.org
place=$HOME/.config/omarchy/plugins/$id

fail() {
  echo "not ok: $1"
  cat "$work/log"
  exit 1
}

git ls-files -zco --exclude-standard | while IFS= read -rd '' file; do [[ ! -e $file ]] || printf '%s\0' "$file"; done |
  tar --null -cf - -T - | tar -xf - -C "$work/repository"
commit() { git -C "$work/repository" add -A && git -C "$work/repository" commit -qm "$1"; }
git -C "$work/repository" init -q -b main && commit first || exit 1

omarchy-plugin-add "file://$work/repository" --yes >"$work/log" 2>&1 || fail "it can't be added"
[[ $(jq -r .id "$place/manifest.json") == "$id" ]] || fail "it isn't where it belongs"
[[ -z $(git -C "$place" status --porcelain) ]] || fail "what was added isn't what is in the repository"
bash "$place/libexec/command.sh" link && [[ $("$HOME/.local/bin/omabento" --version) == "Omabento $(jq -r .version manifest.json)" ]] ||
  fail "the command doesn't run from there"

jq '.version = "99.0.0"' manifest.json >"$work/repository/manifest.json"
commit second
omarchy-plugin-update "$id" --yes >"$work/log" 2>&1 || fail "it can't be updated"
[[ $("$HOME/.local/bin/omabento" --version) == "Omabento 99.0.0" ]] || fail "the command is still the old one"

omarchy-plugin-remove "$id" --yes >"$work/log" 2>&1 || fail "it can't be removed"
[[ ! -e $place ]] || fail "it is still there"

echo "install: added, updated and removed"
