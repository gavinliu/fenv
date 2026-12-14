#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
cd "$temp"
export HOME="$temp/home" FENV_ROOT="$temp/sdk cache" FLUTTER_BUILD_DEFINITIONS="$temp/defs"
export GIT_CONFIG_GLOBAL="$HOME/.gitconfig" GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
export PATH="$repo/bin:$PATH"
unset FENV_VERSION
mkdir -p "$HOME" "$FLUTTER_BUILD_DEFINITIONS" source/bin
version=3.10.0
other=3.9.0
parent=$FENV_ROOT/versions
sdk=$parent/$version
lock=$parent/.$version.lock

git init -q source
cat > source/bin/flutter <<'SDK'
#!/usr/bin/env bash
set -eu
if [[ ${1-} == --version ]]; then
  case "${SETUP_ACTION:-}" in
    fail) echo 'setup failed in stage' >&2; exit 4 ;;
    occupy) mkdir "$DESTINATION"; echo foreign > "$DESTINATION/user-file" ;;
  esac
else
  echo sdk-ready
fi
SDK
cp source/bin/flutter source/bin/dart
chmod +x source/bin/*
git -C source add bin
git -C source -c user.name=test -c user.email=test@example.invalid commit -qm fixture
pin=$(git -C source rev-parse HEAD)
for tag in "$version" "$other"; do
  git -C source tag "$tag"
  printf '%s\tfile://%s/source\t%s\n' "$tag" "$temp" "$pin"
done > "$FLUTTER_BUILD_DEFINITIONS/versions.tsv"

reject() {
  local reason=$1
  shift
  if "$@" >out 2>err; then echo "Unexpected success: $*" >&2; exit 1; fi
  grep -Fq -- "$reason" err || { cat err >&2; exit 1; }
  [[ ! -e $lock && -z $(find "$parent" -name '.install.*' -print) ]]
}

fenv install "$other"
echo untouched > "$parent/$other/note"
fenv local "$version"
fenv global "$other"
[[ ! -e $sdk ]]
reject 'setup failed in stage' env SETUP_ACTION=fail fenv install "$version"
[[ ! -e $sdk ]]

# Respect user-managed destinations, even if one appears during initialization.
reject 'destination appeared' env SETUP_ACTION=occupy DESTINATION="$sdk" fenv install "$version"
reject 'incomplete SDK directory already exists' fenv install "$version"
[[ $(cat "$sdk/user-file") == foreign && ! -e $sdk/flutter ]]
mv "$sdk" irregular
ln -s "$temp/missing" "$sdk"
reject 'incomplete SDK directory already exists' fenv install "$version"
[[ -L $sdk && ! -e $temp/missing ]]
unlink "$sdk"

fenv install "$version"
echo precious > "$sdk/keep-me"
[[ $(fenv exec flutter) == sdk-ready ]]
chmod -x "$sdk/bin/dart"
reject 'incomplete SDK directory already exists' fenv install
[[ ! -x $sdk/bin/dart ]]
mv "$sdk/bin/dart" intact-dart
reject 'incomplete SDK directory already exists' fenv install "$version"
reject 'is not installed' fenv which flutter
reject 'is not installed' fenv exec flutter
[[ $(fenv versions) == "  $other" && ! -e $sdk/bin/dart ]]
mv "$sdk/bin" original-bin
reject 'incomplete SDK directory already exists' flutter-build "$version" "$sdk"
[[ ! -e $sdk/bin && $(cat "$sdk/keep-me") == precious ]]
[[ $(git -C "$sdk" rev-parse HEAD) == "$pin" ]]
[[ $(fenv local) == "$version" && $(fenv global) == "$other" ]]
[[ $(cat "$parent/$other/note") == untouched ]]
printf 'Incomplete SDK preservation checks passed\n'
