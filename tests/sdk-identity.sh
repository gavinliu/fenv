#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
cd "$temp"
export HOME="$temp/home" FENV_ROOT="$temp/sdk cache" FLUTTER_BUILD_DEFINITIONS="$temp/defs"
export PATH="$repo/bin:$PATH" SETUPS="$temp/setups"
export GIT_CONFIG_GLOBAL="$HOME/.gitconfig" GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
unset FENV_VERSION
mkdir -p "$HOME" "$FLUTTER_BUILD_DEFINITIONS" upstream/bin
version=3.10.0
sdk=$FENV_ROOT/versions/$version
url=https://github.com/flutter/flutter.git
catalog=$FLUTTER_BUILD_DEFINITIONS/versions.tsv
define() { printf '%s\t%s\t%s\n' "$version" "$1" "$2" > "$catalog"; }
reject() {
  local expected=$1
  shift
  if "$@" >out 2>err; then echo "Incorrectly reused SDK: $*" >&2; exit 1; fi
  grep -Fq -- "$expected" err
  if grep -Fq 'private-marker' out err; then echo 'Private source printed' >&2; exit 1; fi
  [[ ! -s out && ! -e $FENV_ROOT/versions/.$version.lock && $(cat "$SETUPS") == setup ]]
}

# Git provenance only matters to an explicit install. Existing launchers
# must remain usable without matching checkout metadata.
check_usable() (
  export FENV_VERSION=$version
  [[ $(fenv versions) == "* $version" ]]
  [[ $(fenv which dart) == "$sdk/bin/dart" ]]
  [[ $(fenv exec flutter) == upstream ]]
)

git init -q upstream
cat > upstream/bin/flutter <<'SDK'
#!/usr/bin/env bash
if [[ ${1:-} == --version ]]; then printf 'setup\n' >> "$SETUPS"; else echo upstream; fi
SDK
cp upstream/bin/flutter upstream/bin/dart
chmod +x upstream/bin/*
git -C upstream add bin
git -C upstream -c user.name=test -c user.email=test@example.invalid commit -qm fixture
git -C upstream tag "$version"
pin=$(git -C upstream rev-parse HEAD)
git config --file "$GIT_CONFIG_GLOBAL" "url.file://$temp/upstream.insteadOf" "$url"
define "$url" "$pin"
fenv install latest --source flutter
[[ $(git -C "$sdk" config --local --get remote.origin.url) == "$url" ]]
[[ $(git -C "$sdk" remote get-url origin) == "file://$temp/upstream" ]]
if git -C "$sdk" symbolic-ref -q HEAD; then exit 1; fi
mv upstream offline
printf 'preserve\n' > "$sdk/user-note"
printf '# user edits\n' >> "$sdk/bin/dart"
for request in "$version" latest; do
  [[ $(fenv install "$request") == "Flutter $version is already installed" ]]
done
[[ $(cat "$SETUPS") == setup && $(cat "$sdk/user-note") == preserve ]]
grep -Fq '# user edits' "$sdk/bin/dart"

# Same tag + SHA, different source; and a different pin at the same origin.
private=https://mirror.invalid/private-marker.git
define "$private" "$pin"
reject 'Git origin differs' fenv install "$version"
grep -Fq 'move it aside' err
grep -Fq 'cannot verify SDK provenance' err
check_usable
other=$(git -C offline -c user.name=test -c user.email=test@example.invalid commit --allow-empty -qm next &&
        git -C offline rev-parse HEAD)
define "$url" "$other"
reject "expected commit $other, found $pin" fenv install latest
grep -Fq 'Git commit mismatch' err
define "$private" "$other"
reject 'Git origin differs' flutter-build "$version" "$sdk"
grep -Fq "expected commit $other, found $pin" err
[[ $(git -C "$sdk" rev-parse HEAD) == "$pin" ]]
define "$url" "$pin"

# Missing, duplicate or replaced local origins must not be rescued by global config.
git -C "$sdk" config --add remote.origin.url "$private"
reject 'exactly one local Git origin' fenv install "$version"
git -C "$sdk" config --unset-all remote.origin.url
git config --file "$GIT_CONFIG_GLOBAL" remote.origin.url "$url"
reject 'exactly one local Git origin' fenv install "$version"
define "$url" "$other"
reject "expected commit $other, found $pin" fenv install "$version"
grep -Fq 'Git commit mismatch' err
define "$url" "$pin"
git -C "$sdk" config remote.origin.url "$private"
reject 'Git origin differs' fenv install "$version"
check_usable
git -C "$sdk" config remote.origin.url "$url"

# Non-regular launchers and redirects to other SDKs cannot establish identity.
mv "$sdk/bin/dart" "$sdk/bin/original"
ln -s original "$sdk/bin/dart"
reject 'regular SDK executables' fenv install "$version"
unlink "$sdk/bin/dart"
mkdir "$sdk/bin/dart"
reject 'regular SDK executables' fenv install "$version"
rmdir "$sdk/bin/dart"
mv "$sdk/bin/original" "$sdk/bin/dart"
mv "$sdk" saved
ln -s "$temp/saved" "$sdk"
reject 'real SDK directory' fenv install "$version"
[[ -L $sdk ]]
grep -Fq 'cannot verify SDK provenance' err
check_usable
unlink "$sdk"
mv saved "$sdk"

# A parent checkout does not make this SDK a Git checkout.
git init -q "$FENV_ROOT"
mv "$sdk/.git" metadata
reject 'missing Git checkout metadata' fenv install "$version"
grep -Fq 'cannot verify SDK provenance' err
check_usable
mv metadata "$sdk/.git"
git -C "$sdk" config core.worktree "$FENV_ROOT"
reject 'not the root of its own Git checkout' fenv install "$version"
git --git-dir="$sdk/.git" config --unset core.worktree
mv "$sdk/.git/HEAD" saved-head
printf 'ref: refs/heads/missing\n' > "$sdk/.git/HEAD"
reject 'missing Git HEAD commit' fenv install "$version"
mv saved-head "$sdk/.git/HEAD"

# Model a user moving HEAD. Do not reset it, alter local edits, or refetch.
git -C "$sdk" -c user.name=test -c user.email=test@example.invalid commit --allow-empty -qm upgrade
moved=$(git -C "$sdk" rev-parse HEAD)
reject "expected commit $pin, found $moved" fenv install latest
[[ $(git -C "$sdk" rev-parse HEAD) == "$moved" && $(cat "$sdk/user-note") == preserve ]]
grep -Fq '# user edits' "$sdk/bin/dart"
[[ $(FENV_VERSION=$version fenv exec flutter) == upstream ]]
printf 'Cached SDK identity checks passed\n'
