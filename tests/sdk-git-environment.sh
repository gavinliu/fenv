#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
# Isolate the fixture from host Git settings before simulating a hook.
unset GIT_CONFIG GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE
unset GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_TEMPLATE_DIR
unset GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_DEFAULT_HASH
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_ALLOW_PROTOCOL=file
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
cd "$temp"
temp=$(pwd -P)
export HOME=$temp/home FENV_ROOT=$temp/cache FLUTTER_BUILD_DEFINITIONS=$temp/catalog
export PATH="$repo/bin:$PATH" SETUPS=$temp/setups
unset FENV_VERSION
mkdir -p "$HOME" "$FLUTTER_BUILD_DEFINITIONS"

version=3.29.3
url=https://github.com/flutter/flutter.git
git init -q source
mkdir source/bin
cat > source/bin/flutter <<'SDK'
#!/usr/bin/env bash
set -eu
[[ ${GIT_ALLOW_PROTOCOL-} == file ]]
# Real SDK launchers invoke Git during initialization.
[[ $(git rev-parse --show-toplevel) == "$(pwd -P)" ]]
git rev-parse HEAD >> "$SETUPS"
SDK
cp source/bin/flutter source/bin/dart
chmod +x source/bin/{flutter,dart}
git -C source add bin
git -C source -c user.name=test -c user.email=test@example.invalid commit -qm SDK
git -C source tag "$version"
pin=$(git -C source rev-parse HEAD)
printf '%s\t%s\t%s\n' "$version" "$url" "$pin" > "$FLUTTER_BUILD_DEFINITIONS/versions.tsv"

git init -q caller
cd caller
printf 'staged work\n' > work
git add work
index_before=$(git ls-files --stage)
# Cold clone must retain command-scoped mirror configuration and normal
# protocol policy; only this local fixture can be contacted.
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="url.file://$temp/source.insteadOf" GIT_CONFIG_VALUE_0="$url"

# A hook can supply an absolute repository or a worktree-relative one.
(
  export GIT_DIR="$PWD/.git"
  fenv install "$version"
  [[ $(GIT_ALLOW_PROTOCOL= fenv install "$version") == "Flutter $version is already installed" ]]
)
GIT_DIR=.git GIT_WORK_TREE="$PWD" GIT_INDEX_FILE="$PWD/.git/index" flutter-build "$version" "$temp/relative"
[[ $(cat "$SETUPS") == "$(printf '%s\n%s' "$pin" "$pin")" ]]
[[ $(git -C "$FENV_ROOT/versions/$version" config --local --get remote.origin.url) == "$url" ]]
[[ $(git -C "$FENV_ROOT/versions/$version" rev-parse HEAD) == "$pin" ]]
[[ $(git ls-files --stage) == "$index_before" ]]
if git rev-parse --verify HEAD >/dev/null 2>&1; then
  echo 'Unexpected commit in calling repository' >&2
  exit 1
fi

# A denied file transport stays denied; cold install must not widen it.
if LC_ALL=C GIT_DIR="$PWD/.git" GIT_ALLOW_PROTOCOL=ssh flutter-build "$version" "$temp/denied" >"$temp/out" 2>&1; then
  echo 'Unexpected install with file transport disabled' >&2
  exit 1
fi
grep -Fq "transport 'file' not allowed" "$temp/out"
[[ ! -e $temp/denied ]]
printf 'SDK Git environment checks passed\n'
