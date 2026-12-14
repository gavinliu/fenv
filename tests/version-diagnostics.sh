#!/usr/bin/env bash
set -eu

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
export FENV_ROOT="$temp/sdk cache" FLUTTER_BUILD_DEFINITIONS="$temp/offline"
unset FENV_VERSION
mkdir -p "$temp/project name/src" "$temp/offline"
cd "$temp/project name/src"
project="$temp/project name/.flutter-version"
global=$FENV_ROOT/version
one=3.29.3
two=3.41.10-ohos-1.0.1
for name in "$one" "$two"; do
  bin=$FENV_ROOT/versions/$name/bin
  mkdir -p "$bin"
  for tool in flutter dart; do
    printf '#!/bin/sh\nexit 0\n' > "$bin/$tool"
    chmod +x "$bin/$tool"
  done
done
printf '  %s\n  %s\n' "$one" "$two" > "$temp/unmarked"

check_invalid() {
  local source=$1
  shift
  local status=0
  "$repo/bin/fenv" "$@" > "$temp/out" 2> "$temp/error" || status=$?
  if [[ $1 == versions ]]; then
    [[ $status == 0 ]]
    cmp "$temp/unmarked" "$temp/out"
  else
    [[ $status == 1 && ! -s $temp/out ]]
  fi
  grep -Fq 'invalid Flutter version' "$temp/error"
  grep -Fq "$source" "$temp/error"
}

check_invalid_selection() {
  local source=$1
  check_invalid "$source" versions
  check_invalid "$source" version
  check_invalid "$source" which flutter
  check_invalid "$source" prefix
  check_invalid "$source" exec touch "$temp/ran"
  check_invalid "$source" install
  [[ ! -e $temp/ran ]]
  # Explicit arguments do not depend on the current selection.
  [[ $("$repo/bin/fenv" prefix "$one") == "$FENV_ROOT/versions/$one" ]]
}

printf 'not-a-version\n' > "$global"
check_invalid_selection "$global"
[[ $(cat "$global") == not-a-version ]]

# A valid closer selection still wins over a malformed lower-priority one.
printf '%s\r\n' "$two" > "$project"
[[ $("$repo/bin/fenv" versions) == "  $one"$'\n'"* $two" ]]
printf '%s\n' "$one" > "$global"
: > "$project"
check_invalid_selection "$project"
[[ -f $project && ! -s $project ]]
export FENV_VERSION=$one
[[ $("$repo/bin/fenv" versions) == "* $one"$'\n'"  $two" ]]

printf '%s\n' "$two" > "$project"
export FENV_VERSION=broken
check_invalid_selection FENV_VERSION
[[ $(cat "$project") == "$two" && $(cat "$global") == "$one" ]]
export FENV_VERSION=system
"$repo/bin/fenv" versions > "$temp/out" 2> "$temp/error"
cmp "$temp/unmarked" "$temp/out"
[[ ! -s $temp/error ]]
# An empty inventory is valid. An occupied, non-directory path is not.
export FENV_ROOT="$temp/empty" FENV_VERSION=broken
"$repo/bin/fenv" versions > "$temp/out" 2> "$temp/error"
[[ ! -s $temp/out && ! -e $FENV_ROOT ]]
grep -Fq 'invalid Flutter version in FENV_VERSION' "$temp/error"
mkdir "$FENV_ROOT"
: > "$FENV_ROOT/versions"
: > "$temp/not-a-root"
for root in "$FENV_ROOT" "$temp/not-a-root"; do
  if FENV_ROOT="$root" "$repo/bin/fenv" versions > "$temp/out" 2> "$temp/error"; then exit 1; fi
  [[ ! -s $temp/out ]]
  grep -Fq 'cannot list installed SDKs' "$temp/error"
done
printf 'Version diagnostics tests passed\n'
