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

# A NUL is not whitespace. Bash command substitution used to silently join
# the two halves into an installed tag, or discard a NUL after a newline.
printf '%s\n' "$two" > "$temp/.flutter-version"
printf '3.2\0009.3\n' > "$project"
cp "$project" "$temp/original"
check_invalid_selection "$project" 'NUL byte'
(cd .. && diagnostic='NUL byte' check_invalid "$project" local)
cmp "$project" "$temp/original"
[[ $(FENV_VERSION="$two" "$repo/bin/fenv" which flutter) == "$FENV_ROOT/versions/$two/bin/flutter" ]]
for shell in bash zsh; do
  command -v "$shell" >/dev/null || continue
  PATH="$repo/bin:$PATH" "$shell" -f -s -- "$shell" "$project" <<'CHECK'
set -eu
setup=$(fenv init "$1") || exit 1
eval "$setup" || exit 1
for tool in flutter dart; do
  [[ $(command -v "$tool") == "$FENV_ROOT/shims/$tool" ]] || exit 1
  rc=0
  "$tool" >out 2>err || rc=$?
  [[ $rc == 1 && ! -s out ]] || exit 1
  grep -Fq "invalid Flutter version in $2: NUL byte" err
done
CHECK
done

# Only a consulted file matters. A closer file, explicit selection, or
# explicit SDK argument still works. Replacing the file repairs it at once.
for ending in '' $'\n' $'\r\n' $'\n\n'; do
  printf '%s%s' "$two" "$ending" > replacement
  mv replacement .flutter-version
  [[ $("$repo/bin/fenv" local) == "$two" ]]
  [[ $("$repo/bin/fenv" prefix) == "$FENV_ROOT/versions/$two" ]]
done
for content in " $two" "$two " "$one"$'\n'"$two"; do
  printf '%s\n' "$content" > .flutter-version
  diagnostic='invalid Flutter version' check_invalid "$PWD/.flutter-version" version
done
rm .flutter-version "$project" "$temp/.flutter-version"
printf '%s\n\000' "$one" > "$global"
check_invalid_selection "$global" 'NUL byte'
diagnostic='NUL byte' check_invalid "$global" global
printf '\000system\r\n' > "$global"
diagnostic='NUL byte' check_invalid "$global" version
printf '%s\r\n' "$two" > "$project"
[[ $("$repo/bin/fenv" prefix) == "$FENV_ROOT/versions/$two" ]]
rm "$project" "$global"

# Missing files allow fallback. Valid symlinks, including CRLF, still work.
[[ $("$repo/bin/fenv" version) == 'system (set by default)' ]]
[[ $(FENV_ROOT="$temp/new/root" "$repo/bin/fenv" version) == 'system (set by default)' ]]
ln -s missing "$temp/broken-root"
if FENV_ROOT="$temp/broken-root" "$repo/bin/fenv" version 2> "$temp/error"; then exit 1; fi
grep -Fq "$temp/broken-root/version" "$temp/error"

# Normal version discovery must not start a subprocess for every level.
# Record actual external stat invocations at the public CLI boundary.
(
  export REAL_STAT=$(command -v stat) STAT_CALLS="$temp/stat-calls"
  mkdir -p "$temp/count-stat" "$temp/project with spaces/a/b/c/d/e/f"
  cat > "$temp/count-stat/stat" <<'WRAP'
#!/bin/sh
LC_ALL=C; export LC_ALL
if [ -n "${CHECK_STAT_BUDGET:-}" ]; then
  bytes=0
  for arg do bytes=$((bytes + ${#arg} + 16)); done
  [ "$bytes" -le 32768 ] || exit 2
fi
printf '%s\n' "$#" >> "$STAT_CALLS"
if [ -n "${ARRIVING_CONFIG:-}" ] &&
   [ "$(wc -l < "$STAT_CALLS")" -eq "${ARRIVAL_BATCH:-1}" ]; then
  mv "$ARRIVING_CONFIG" "$1" || exit 2
fi
exec "$REAL_STAT" "$@"
WRAP
  chmod +x "$temp/count-stat/stat"
  export PATH="$temp/count-stat:$PATH"
  cd "$temp/project with spaces"
  printf 'system\n' > .flutter-version
  : > "$STAT_CALLS"
  "$repo/bin/fenv" exec /usr/bin/true
  [[ ! -s $STAT_CALLS ]]
  cd a/b/c/d/e/f
  "$repo/bin/fenv" exec /usr/bin/true
  [[ $(wc -l < "$STAT_CALLS") -eq 1 ]]
  # A closer config appearing during confirmation must not expose the parent.
  : > "$STAT_CALLS"
  printf '%s\n' "$two" > arriving
  if ARRIVING_CONFIG="$PWD/arriving" "$repo/bin/fenv" exec touch "$temp/ran"; then exit 1; fi 2> "$temp/error"
  [[ ! -e $temp/ran ]]
  grep -Fq "version selection changed during lookup" "$temp/error"
  [[ $("$repo/bin/fenv" version) == "$two (set by $PWD/.flutter-version)" ]]

  # Accumulated path arguments must stay bounded, even if each single path
  # is short enough on macOS. No need to depend on the host's actual ARG_MAX.
  cd "$temp/project with spaces"
  deep=$PWD
  for (( i=0; i<110; i++ )); do deep=$deep/nested; done
  mkdir -p "$deep"
  cd "$deep"
  : > "$STAT_CALLS"
  export CHECK_STAT_BUDGET=1
  [[ $("$repo/bin/fenv" version) == "system (set by $temp/project with spaces/.flutter-version)" ]]
  calls=$(wc -l < "$STAT_CALLS")
  [[ $calls -gt 1 && $calls -lt 110 ]]
  # Confirmation of later batches must also reject a newly occupied entry.
  : > "$STAT_CALLS"
  printf '%s\n' "$two" > arriving
  if ARRIVING_CONFIG="$PWD/arriving" ARRIVAL_BATCH=2 "$repo/bin/fenv" exec touch "$temp/ran"; then exit 1; fi 2> "$temp/error"
  [[ ! -e $temp/ran && $(wc -l < "$STAT_CALLS") -eq 2 ]]
  grep -Fq "version selection changed during lookup" "$temp/error"
)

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
