#!/usr/bin/env bash
set -eu

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
export PATH="$repo/bin:$PATH"
unset FENV_VERSION
mkdir "$temp/fail"
printf '#!/bin/sh\nexit 1\n' > "$temp/fail/mv"
chmod +x "$temp/fail/mv"

for shell in bash zsh; do
  command -v "$shell" >/dev/null || continue
  "$shell" -f -s -- "$temp" "$shell" <<'CHECK'
set -eu
temp=$1
export FENV_ROOT="$temp/$2/sdk cache/"
mkdir -p "$temp/$2/work tree"
cd "$temp/$2/work tree"
fenv_init_script="$(fenv init "$2")" || exit $?
eval "$fenv_init_script" || exit $?

for scope in local global; do
  if [[ $scope == local ]]; then file=$PWD/.flutter-version; else file=$FENV_ROOT/version; fi
  fenv "$scope" 3.29.3
  fenv "$scope" 3.32.0
  [[ $(fenv "$scope") == 3.32.0 ]]

  # A failed rename must preserve the previous version and clean up the temp file.
  if PATH="$temp/fail:$PATH" fenv "$scope" system; then exit 1; fi
  [[ $(fenv "$scope") == 3.32.0 ]]
  [[ -z $(find "${file%/*}" -name "${file##*/}.*" -print) ]]

  # A directory must not silently receive the temp file, even via a symlink.
  mv "$file" "$temp/$2/$scope.saved"
  mkdir "$file"
  printf 'keep\n' > "$file/marker"
  for kind in dir link; do
    if [[ $kind == link ]]; then
      mv "$file" "$temp/$2/$scope.target"
      ln -s "$temp/$2/$scope.target/" "$file"
    fi
    if fenv "$scope" 3.29.3 2>"$temp/error"; then exit 1; fi
    grep -Fq "$file" "$temp/error"
    [[ -d $file && $(cat "$file/marker") == keep ]]
    [[ -z $(find -H "$file" -mindepth 1 ! -name marker -print) ]]
    [[ -z $(find "${file%/*}" -name "${file##*/}.*" -print) ]]
  done
  [[ -L $file ]]
done
printf 'Version write tests passed (%s)\n' "$2"
CHECK
done
