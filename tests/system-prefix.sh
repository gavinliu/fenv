#!/usr/bin/env bash
set -eu

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
temp=$(cd -- "$temp" && pwd -P)
trap 'rm -rf -- "$temp"' EXIT
cd "$temp"
export HOME="$temp/home" FENV_ROOT="$temp/fenv" FENV_VERSION=system
sdk="$temp/real SDK [1]"
mkdir -p "$HOME" "$sdk/bin" "$sdk/packages/flutter" brew/bin tools
printf 'name: flutter\n' > "$sdk/packages/flutter/pubspec.yaml"
for tool in flutter dart; do
  printf '#!/bin/sh\necho called >> "$HOME/marker"\necho %s\n' "$tool" > "$sdk/bin/$tool"
  chmod +x "$sdk/bin/$tool"
done

# A package manager's bin directory is not the SDK. Follow both kinds of
# link and directory aliases, but keep the command selected by PATH intact.
ln -s "$sdk" current
ln -s "$temp/current/bin/flutter" tools/tool
ln -s ../../tools/tool brew/bin/flutter
ln -s "$sdk/bin/dart" brew/bin/dart
cli=$repo/bin/fenv
[[ $(PATH="$sdk/bin:$PATH" "$cli" prefix system) == "$sdk" ]]
[[ $(PATH="brew/bin:$PATH" "$cli" prefix) == "$sdk" ]]
export PATH="$temp/brew/bin:$PATH"
[[ $("$cli" prefix system) == "$sdk" ]]
[[ $("$cli" which flutter) == "$temp/brew/bin/flutter" ]]
mv "$sdk/bin/flutter" "$sdk/launcher"
ln -s ../launcher "$sdk/bin/flutter"
[[ $("$cli" prefix) == "$sdk" ]]

reject_prefix() {
  if "$cli" prefix system >out 2>err; then echo "Unexpected prefix: $(cat out)" >&2; exit 1; fi
  [[ ! -s out ]]
  grep -Fq 'cannot identify a Flutter SDK' err
}
# Historical Flutter SDKs had no bin/dart launcher.
unlink "$sdk/bin/dart"
[[ $("$cli" prefix) == "$sdk" ]]
mv "$sdk/packages/flutter/pubspec.yaml" "$sdk/manifest"
reject_prefix
mv "$sdk/manifest" "$sdk/packages/flutter/pubspec.yaml"
# Two unrelated wrappers in the same bin directory are not an SDK either.
unlink brew/bin/flutter
unlink brew/bin/dart
cp "$sdk/launcher" brew/bin/flutter
cp "$sdk/launcher" brew/bin/dart
reject_prefix
cp "$sdk/launcher" tools/flutter
PATH="$temp/tools:$PATH" reject_prefix
[[ ! -e $HOME/marker ]]
[[ $("$cli" which flutter) == "$temp/brew/bin/flutter" ]]
[[ $("$cli" exec flutter) == flutter && $(cat "$HOME/marker") == called ]]
printf 'System SDK prefix checks passed\n'
