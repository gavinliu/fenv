#!/usr/bin/env bash
set -eu

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
cd "$temp"
export HOME="$temp/home" FENV_ROOT="$temp/sdk cache" FENV_VERSION=system
export PATH="$repo/bin:$PATH" LC_ALL=C FLUTTER_BUILD_DEFINITIONS="$temp/no-catalog"
versions=$FENV_ROOT/versions
mkdir -p "$HOME" "$versions/3.29.3/bin"
for tool in flutter dart; do
  printf '#!/bin/sh\necho called >> "$HOME/marker"\n' > "$versions/3.29.3/bin/$tool"
  chmod +x "$versions/3.29.3/bin/$tool"
done

# All aliases have working launchers. Only selectable SDK names belong
# in the inventory, including custom versions outside the local catalog.
names=(1.17.0-3.2.pre 3.22.3+ohos-1.1.8-beta 3.29.3 3.41.10-ohos-1.0.1 9.0.0-local+42)
for name in "${names[@]}" 1.2.3.bak stable system latest '3.29.3 copy' $'3.29.3\nextra'; do
  [[ $name == 3.29.3 ]] || ln -s 3.29.3 "$versions/$name"
done
mkdir -p "$versions/4.0.0/bin"
ln -s ../../3.29.3/bin/flutter "$versions/4.0.0/bin/flutter"
ln -s missing "$versions/5.0.0"

printf '  %s\n' "${names[@]}" > expected
fenv versions > out 2>err
cmp expected out
[[ ! -s err ]]
export FENV_VERSION=9.0.0-local+42
[[ $(fenv prefix) == "$versions/$FENV_VERSION" ]]
sed 's/^  9/* 9/' expected > marked
fenv versions > out
cmp marked out
FENV_VERSION=stable fenv versions > out 2>err
cmp expected out
grep -Fq 'invalid Flutter version in FENV_VERSION: stable' err

# system is a built-in choice, not an uninstallable SDK.
printf '%s\n' "${names[@]}" > installed
for flag in --force -f; do
  fenv --complete uninstall "$flag" > out
  cmp installed out
done
[[ $(fenv --complete uninstall) == "$(printf '%s\n' --force --cleanup "${names[@]}")" ]]
[[ $(fenv --complete shell) == "$(printf '%s\n' system --unset "${names[@]}")" ]]
[[ $(fenv --complete prefix) == "$(printf '%s\n' system "${names[@]}")" ]]

eval "$(fenv completions bash)"
COMP_WORDS=(fenv prefix '')
COMP_CWORD=2
_fenv_completion
[[ ${COMPREPLY[*]} == "system ${names[*]}" ]]
zsh -fc '
  compdef() { :; }
  compadd() { printf "%s\n" "$@"; }
  eval "$(fenv completions zsh)"
  words=(fenv uninstall --force "")
  CURRENT=4
  _fenv_completion
' > out
printf '%s\n' -- "${names[@]}" > expected
cmp expected out
# Cleanup completes detached uninstall records, not installed SDKs. The
# same version may have both a leftover and a healthy new installation.
for name in 3.29.3 8.0.0-local 1.2.0 1.2.1 1.2.2 1.2.3 1.2.4 system; do
  mkdir "$versions/.uninstall-$name"
done
printf '3.29.3\n' > "$versions/.uninstall-3.29.3/.fenv-uninstall"
printf '8.0.0-local\n' > "$versions/.uninstall-8.0.0-local/.fenv-uninstall"
# 1.2.0 is unmarked; exclude wrong, binary, symlinked and reserved records.
printf '3.29.3\n' > "$versions/.uninstall-1.2.1/.fenv-uninstall"
printf '1.2.2\000\n' > "$versions/.uninstall-1.2.2/.fenv-uninstall"
printf '1.2.3\n' > "$temp/foreign-marker"
ln -s "$temp/foreign-marker" "$versions/.uninstall-1.2.3/.fenv-uninstall"
rmdir "$versions/.uninstall-1.2.4"
mkdir "$temp/foreign-dir"
printf '1.2.4\n' > "$temp/foreign-dir/.fenv-uninstall"
ln -s "$temp/foreign-dir" "$versions/.uninstall-1.2.4"
printf 'system\n' > "$versions/.uninstall-system/.fenv-uninstall"

printf '%s\n' 3.29.3 8.0.0-local > expected
fenv --complete uninstall --cleanup > out
cmp expected out
for flag in -f --force; do
  for first in "$flag" --cleanup; do
    if [[ $first == --cleanup ]]; then second=$flag; else second=--cleanup; fi
    fenv --complete uninstall "$first" "$second" > out
    cmp expected out
  done
  fenv --complete uninstall "$flag" > out
  cmp installed out
done
[[ -z $(fenv --complete uninstall --cleanup 3.29.3) ]]

COMP_WORDS=(fenv uninstall -f --cleanup '8.')
COMP_CWORD=4
_fenv_completion
[[ ${#COMPREPLY[@]} == 1 && ${COMPREPLY[0]} == 8.0.0-local ]]
zsh -fc '
  compdef() { :; }
  compadd() { printf "%s\n" "$@"; }
  eval "$(fenv completions zsh)"
  words=(fenv uninstall --cleanup --force "")
  CURRENT=5
  _fenv_completion
' > out
printf '%s\n' -- 3.29.3 8.0.0-local > expected
cmp expected out

# Explicit cleanup targets only the detached record, never the new SDK.
fenv uninstall --cleanup -f 3.29.3 > out
[[ ! -e $versions/.uninstall-3.29.3 && -x $versions/3.29.3/bin/flutter ]]
[[ $(fenv --complete uninstall --cleanup) == 8.0.0-local ]]
[[ ! -e $HOME/marker ]]
printf 'Version inventory tests passed\n'
