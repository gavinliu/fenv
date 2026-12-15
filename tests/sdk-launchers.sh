#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
cd "$temp"
export HOME="$temp/home" FENV_ROOT="$temp/sdk cache"
export PATH="$repo/bin:$temp/system:$PATH"
unset FENV_VERSION
source "$repo/libexec/fenv-common"

version=3.10.0
sdk=$FENV_ROOT/versions/$version
mkdir -p "$HOME" "$sdk/bin" system
for tool in flutter dart; do
  printf '#!/bin/sh\necho managed\n' > "$sdk/bin/$tool"
  printf '#!/bin/sh\necho system\n' > "system/$tool"
  chmod +x "$sdk/bin/$tool" "system/$tool"
done
fenv local "$version"
fenv init bash >/dev/null

reject() {
  if "$@" >out 2>err; then echo "Unexpected success: $*" >&2; exit 1; fi
  [[ ! -s out ]] || exit 1
  grep -Fq "Flutter $version is not installed" err || { cat err >&2; exit 1; }
}

for tool in flutter dart; do
  launcher=$sdk/bin/$tool
  mv "$launcher" "$launcher.real"
  mkdir "$launcher"
  # A searchable directory passes -x but must not send exec to the system tool.
  reject fenv exec "$tool"
  reject fenv which "$tool"
  reject fenv prefix
  reject "$FENV_ROOT/shims/$tool"
  [[ -z $(fenv versions) ]] || exit 1
  [[ $(fenv --complete prefix) == system ]] || exit 1
  reject fenv uninstall --force "$version"
  if sdk_has_launchers "$sdk"; then echo "Accepted directory: $launcher" >&2; exit 1; fi
  [[ $(FENV_VERSION=system fenv exec "$tool") == system ]] || exit 1

  rmdir "$launcher"
  ln -s "$tool.real" "$launcher"
  sdk_has_launchers "$sdk"
  [[ $(fenv which "$tool") == "$launcher" ]] || exit 1
  [[ $(fenv exec "$tool") == managed ]] || exit 1
  [[ $(fenv versions) == "* $version" ]] || exit 1
  [[ $(fenv --complete prefix) == "system"$'\n'"$version" ]] || exit 1
done
fenv uninstall --force "$version"
[[ ! -e $sdk ]] || exit 1
printf 'SDK launcher checks passed\n'

# A fresh checkout must pass the same file checks before initialization.
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$HOME/.gitconfig" GIT_ALLOW_PROTOCOL=file
export FLUTTER_BUILD_DEFINITIONS=$temp
git init -q source
mkdir -p source/bin/dart
printf '#!/bin/sh\necho initialized > "$HOME/marker"\n' > source/bin/flutter
chmod +x source/bin/flutter
touch source/bin/dart/placeholder
git -C source add bin
git -C source -c user.name=test -c user.email=test@example.invalid commit -qm fixture
git -C source tag "$version"
printf '%s\tfile://%s/source\t%s\n' "$version" "$temp" "$(git -C source rev-parse HEAD)" > versions.tsv
if fenv install "$version" >out 2>err; then echo 'Installed a directory as Dart' >&2; exit 1; fi
grep -Fq 'checkout does not contain Flutter and Dart executables' err || { cat err >&2; exit 1; }
[[ ! -e $sdk && ! -e $HOME/marker ]] || exit 1
printf 'Fresh checkout launcher checks passed\n'
