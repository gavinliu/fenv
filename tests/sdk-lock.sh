#!/usr/bin/env bash
set -eu

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
export FENV_ROOT="$temp/sdk cache" FLUTTER_BUILD_DEFINITIONS="$temp/offline"
unset FENV_VERSION RELEASE_LOCK EXPECTED_PID
version=3.29.3
parent=$FENV_ROOT/versions
sdk=$parent/$version
lock=$parent/.$version.lock
trap 'chmod u+w "$parent" 2>/dev/null || :; rm -rf -- "$temp"' EXIT
mkdir -p "$temp/source/bin" "$temp/tools" "$temp/offline"
cd "$temp"
cat > "$temp/source/bin/flutter" <<'SDK'
#!/bin/sh
set -eu
printf 'Staging Flutter %s (PID %s) at %s\n' "$TAG" "$(cat "$LOCK/pid")" "${PWD%/flutter}" > "$RECORD"
SDK
printf '#!/bin/sh\nexit 0\n' > "$temp/source/bin/dart"
chmod +x "$temp/source/bin/"*
git init -q "$temp/source"
git -C "$temp/source" add bin
git -C "$temp/source" -c user.name=test -c user.email=test@example.invalid commit -qm fixture
git -C "$temp/source" tag "$version"
printf '%s\tfile://%s/source\t%s\n' "$version" "$temp" "$(git -C "$temp/source" rev-parse HEAD)" > "$FLUTTER_BUILD_DEFINITIONS/versions.tsv"
TAG=$version LOCK=$lock RECORD=$temp/observed "$repo/bin/fenv" install "$version" 2> "$temp/log"
grep -Fxq "$(cat "$temp/observed")" "$temp/log"
[[ -x $sdk/bin/flutter && -x $sdk/bin/dart && ! -e $lock ]]

# Exercise the real CLIs against an already-installed SDK. Intercept only
# sleep so a regression cannot stall the suite for the ten-minute timeout.
export PATH="$repo/bin:$temp/tools:$PATH" WAITED="$temp/waited"
cat > "$temp/tools/sleep" <<'MOCK'
#!/usr/bin/env bash
set -eu
[[ $1 == 1 && ! -e $WAITED ]] || exit 99
: > "$WAITED"
if [[ -n ${RELEASE_LOCK:-} ]]; then
  [[ $(cat "$RELEASE_LOCK/pid") == "$EXPECTED_PID" ]]
  rm "$RELEASE_LOCK/pid"
  rmdir "$RELEASE_LOCK"
fi
MOCK
chmod +x "$temp/tools/sleep"

expect_failure() {
  local message=$1
  shift
  rm -f "$WAITED"
  if "$@" > "$temp/out" 2> "$temp/error"; then
    printf 'Expected failure: %s\n' "$*" >&2
    exit 1
  fi
  grep -Fq "$message" "$temp/error" || { cat "$temp/error" >&2; exit 1; }
  [[ -x $sdk/bin/flutter && -x $sdk/bin/dart ]]
}

# A visible owner must be left alone until it releases the lock.
mkdir "$lock"
printf '%s\n' "$$" > "$lock/pid"
RELEASE_LOCK="$lock" EXPECTED_PID=$$ fenv install "$version" 2> "$temp/error"
[[ -f $WAITED && ! -e $lock ]]
grep -q 'Waiting for the SDK lock' "$temp/error"

# Reap a real process. A dead PID is a diagnostic, not permission to delete.
true &
gone=$!
wait "$gone"
mkdir "$lock"
printf '%s\n' "$gone" > "$lock/pid"
other=$(mktemp -d "$parent/.install.XXXXXX")
printf 'untouched\n' > "$other/keep"
expect_failure 'possibly stale lock' fenv install "$version"
grep -Fq "$lock" "$temp/error"
grep -Fq 'PID alone' "$temp/error"
grep -Fq 'children' "$temp/error"
grep -Fq 'Staging Flutter' "$temp/error"
grep -Fq 'confirming no install or uninstall is running' "$temp/error"
[[ -f $WAITED && $(cat "$lock/pid") == "$gone" ]]
expect_failure 'possibly stale lock' env owns_lock=1 fenv uninstall --force "$version"
[[ $(cat "$lock/pid") == "$gone" ]]

# Missing, malformed and indirect PID files must not be reclaimed.
rm "$lock/pid"
expect_failure 'missing, unreadable or invalid' flutter-build "$version" "$sdk"
[[ -d $lock && ! -e $lock/pid ]]
printf '%s\n' 'invalid' > "$lock/pid"
expect_failure 'missing, unreadable or invalid' fenv install "$version"
[[ $(cat "$lock/pid") == invalid ]]
mv "$lock/pid" "$temp/foreign"
ln -s "$temp/foreign" "$lock/pid"
expect_failure 'missing, unreadable or invalid' fenv install "$version"
[[ -L $lock/pid && $(cat "$temp/foreign") == invalid ]]
rm "$lock/pid"
rmdir "$lock"
ln -s "$temp/tools" "$lock"
expect_failure 'lock path is occupied' fenv install "$version"
[[ -L $lock && ! -e $WAITED ]]
rm "$lock"

chmod a-w "$parent"
if [[ ! -w $parent ]]; then
  expect_failure 'cannot create SDK lock' flutter-build "$version" "$sdk"
  [[ ! -e $lock && ! -e $WAITED ]]
  chmod u+w "$parent"
  mkdir "$lock"
  printf '%s\n' "$$" > "$lock/pid"
  chmod a-w "$parent"
  expect_failure 'cannot create SDK lock' fenv install "$version"
  [[ ! -e $WAITED && $(cat "$lock/pid") == "$$" ]]
  chmod u+w "$parent"
  rm "$lock/pid"
  rmdir "$lock"
else
  printf 'Skipped read-only directory check: user can still write\n' >&2
fi
chmod u+w "$parent"

# A lock may disappear between mkdir failure and inspection. Retry at once.
source "$repo/libexec/fenv-sdk-lock"
die() { printf '%s\n' "$*" >&2; exit 1; }
mkdir() {
  if [[ ! -e $temp/retry ]]; then : > "$temp/retry"; return 1; fi
  command mkdir "$@"
}
acquire_sdk_lock "$sdk"
unset -f mkdir
[[ -f $temp/retry && -f $lock/pid && ! -e $WAITED ]]

# Cleanup must not remove another owner's PID after a replacement.
printf '%s\n' "$gone" > "$lock/pid"
release_sdk_lock
[[ $(cat "$lock/pid") == "$gone" ]]
rm "$lock/pid"
rmdir "$lock"
fenv uninstall --force "$version"
[[ ! -e $sdk && ! -e $lock ]]
[[ $(cat "$other/keep") == untouched ]]
printf 'SDK lock tests passed\n'
