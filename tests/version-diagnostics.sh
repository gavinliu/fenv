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
  grep -Fq "$diagnostic" "$temp/error"
  grep -Fq "$source" "$temp/error"
}

check_invalid_selection() {
  local source=$1 diagnostic=${2:-invalid Flutter version}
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

# An unusable entry must stop selection, not expose a lower-priority SDK.
unset FENV_VERSION
"$repo/bin/fenv" init bash > /dev/null
rm "$project"
printf '%s\n' "$one" > "$temp/.flutter-version"
for file in "$project" "$global"; do
  if [[ $file == "$global" ]]; then
    rm "$temp/.flutter-version" "$global"
  fi
  for kind in directory dangling fifo unreadable; do
    case "$kind" in
      directory) mkdir "$file" ;;
      dangling) ln -s missing "$file" ;;
      fifo) mkfifo "$file" ;;
      unreadable)
        printf '%s\n' "$two" > "$file"
        chmod 000 "$file"
        if [[ -r $file ]]; then rm -f "$file"; continue; fi
        ;;
    esac
    check_invalid_selection "$file" 'cannot read version file'
    if [[ $file == "$global" ]]; then
      if "$repo/bin/fenv" global 2> "$temp/error"; then exit 1; fi
    else
      if (cd .. && "$repo/bin/fenv" local) 2> "$temp/error"; then exit 1; fi
    fi
    grep -Fq "cannot read version file: $file" "$temp/error"
    for tool in flutter dart; do
      if "$FENV_ROOT/shims/$tool" 2> "$temp/error"; then exit 1; fi
      grep -Fq "$file" "$temp/error"
    done
    [[ $(FENV_VERSION=$two "$repo/bin/fenv" prefix) == "$FENV_ROOT/versions/$two" ]]
    if [[ $kind == directory ]]; then rmdir "$file"; else rm -f "$file"; fi
  done
done

# Missing files allow fallback. Valid symlinks, including CRLF, still work.
[[ $("$repo/bin/fenv" version) == 'system (set by default)' ]]
[[ $(FENV_ROOT="$temp/new/root" "$repo/bin/fenv" version) == 'system (set by default)' ]]
ln -s missing "$temp/broken-root"
if FENV_ROOT="$temp/broken-root" "$repo/bin/fenv" version 2> "$temp/error"; then exit 1; fi
grep -Fq "$temp/broken-root/version" "$temp/error"

# If the no-follow lookup itself cannot run, do not treat it as a miss.
mkdir "$temp/unavailable-stat"
printf '#!/bin/sh\nexit 126\n' > "$temp/unavailable-stat/stat"
chmod +x "$temp/unavailable-stat/stat"
if PATH="$temp/unavailable-stat:$PATH" "$repo/bin/fenv" version 2> "$temp/error"; then exit 1; fi
grep -Fq "cannot check version file: $PWD/.flutter-version" "$temp/error"
forced=$(PATH="$temp/unavailable-stat:$PATH" FENV_VERSION="$one" "$repo/bin/fenv" version)
[[ $forced == "$one (set by FENV_VERSION)" ]]

printf '%s\r\n' "$two" > "$temp/selection"
ln -s ../selection "$project"
[[ $("$repo/bin/fenv" version) == "$two (set by $project)" ]]
rm "$project"
ln -s ../selection "$global"
[[ $("$repo/bin/fenv" version) == "$two (set by $global)" ]]
mkdir "$temp/locked"
chmod 000 "$temp/locked"
if [[ ! -x $temp/locked ]]; then
  if FENV_ROOT="$temp/locked/new" "$repo/bin/fenv" version 2> "$temp/error"; then exit 1; fi
  grep -Fq "$temp/locked/new/version" "$temp/error"
fi
chmod 700 "$temp/locked"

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
