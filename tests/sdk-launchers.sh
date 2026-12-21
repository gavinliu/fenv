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
pin_launchers() {
  git -C source add -A
  git -C source -c user.name=test -c user.email=test@example.invalid commit -qm fixture
  git -C source tag -f "$version" >/dev/null
  printf '%s\tfile://%s/source\t%s\n' "$version" "$temp" "$(git -C source rev-parse HEAD)" > versions.tsv
}

reject_checkout() {
  pin_launchers
  if fenv install "$version" >out 2>err; then echo 'Accepted an invalid launcher' >&2; exit 1; fi
  grep -Fq 'checkout does not contain Flutter and Dart executables' err || { cat err >&2; exit 1; }
  [[ ! -e $sdk && ! -e $HOME/marker && ! -e $FENV_ROOT/versions/.$version.lock ]]
}

reject_checkout  # searchable directory
mv source/bin/dart/placeholder source/not-executable
rmdir source/bin/dart
cp source/bin/flutter "$FENV_ROOT/versions/outside"
for target in missing dart ../not-executable "$FENV_ROOT/versions/outside" ../../../outside; do
  ln -s "$target" source/bin/dart
  reject_checkout
  unlink source/bin/dart
done

# Initialization may change an initially valid entry. Never publish it if
# a repeat install would then be unable to use it.
cp source/bin/flutter source/bin/dart
printf 'unlink bin/dart\n' >> source/bin/flutter
pin_launchers
if fenv install "$version" >out 2>err; then echo 'Published a broken SDK' >&2; exit 1; fi
grep -Fq 'initialization left invalid' err
[[ ! -e $sdk && $(cat "$HOME/marker") == initialized ]]
unlink "$HOME/marker"
unlink source/bin/flutter
mv source/bin/dart source/bin/original

# A relative launcher may traverse another tracked link, including a
# directory. Run both shims after the SDK moves out of its staging area.
mkdir "source/tool files"
cat > "source/tool files/entry" <<'SDK'
#!/bin/sh
if [ "${1:-}" = --version ]; then echo setup >> "$HOME/marker"; else echo managed; fi
SDK
chmod +x "source/tool files/entry"
ln -s '../tool files' source/bin/tools
ln -s tools/entry source/bin/flutter
ln -s ./flutter source/bin/dart
pin_launchers
fenv install "$version"
for tool in flutter dart; do
  [[ $("$FENV_ROOT/shims/$tool") == managed ]]
done
echo keep > "$sdk/note"
[[ $(fenv install "$version") == "Flutter $version is already installed" ]]
[[ $(cat "$HOME/marker") == setup && $(cat "$sdk/note") == keep ]]

# Another working link is not the one recorded in the SDK.
unlink "$sdk/bin/dart"
ln -s original "$sdk/bin/dart"
if fenv install "$version" >out 2>err; then echo 'Accepted a replaced link' >&2; exit 1; fi
grep -Fq 'regular SDK executables' err
[[ $(readlink "$sdk/bin/dart") == original && $(cat "$sdk/note") == keep ]]
printf 'Fresh and cached launcher checks passed\n'
