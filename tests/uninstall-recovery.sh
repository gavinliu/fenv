#!/usr/bin/env bash
set -eu

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
cd "$temp"
export HOME="$temp/home" FENV_ROOT="$temp/sdk cache" PATH="$repo/bin:$PATH"
unset FENV_VERSION
version=3.29.3
other=3.41.10-ohos-1.0.1
versions=$FENV_ROOT/versions
sdk=$versions/$version
pending=$versions/.uninstall-$version
trap 'chmod u+w "$sdk/bin/cache" "$pending/sdk/bin/cache" 2>/dev/null || :; rm -rf -- "$temp"' EXIT

make_sdk() {
  mkdir -p "$1/bin/cache"
  for tool in flutter dart; do
    printf '#!/bin/sh\necho %s\n' "$2" > "$1/bin/$tool"
    chmod +x "$1/bin/$tool"
  done
}

reject() {
  local message=$1
  shift
  if fenv uninstall "$@" </dev/null >out 2>err; then
    echo "Unexpected success: fenv uninstall $*" >&2; exit 1
  fi
  [[ ! -s out && ! -e $versions/.$version.lock ]]
  grep -Fq "$message" err || { cat err >&2; exit 1; }
}

mkdir -p "$HOME" "$versions/.uninstall.legacy/sdk"
make_sdk "$sdk" old
make_sdk "$versions/$other" other

# The warning checks the global file even with an overriding selection.
# A warning must neither bypass confirmation nor rewrite the selection.
for selected in "$version" "$other"; do
  for ending in $'\n' $'\r\n'; do
    printf '%s%s' "$selected" "$ending" > original
    cp original "$FENV_ROOT/version"
    [[ $(fenv global) == "$selected" ]]
    FENV_VERSION=system reject 'requires confirmation' "$selected"
    grep -Fxq "fenv: Flutter $selected is selected by $FENV_ROOT/version" err
    cmp original "$FENV_ROOT/version"
    [[ -x $versions/$selected/bin/flutter && ! -e $versions/.$selected.lock ]]
  done
done
for selected in "$other" system invalid; do
  printf '%s\r\n' "$selected" > "$FENV_ROOT/version"
  reject 'requires confirmation' "$version"
  if grep -Fq "is selected by $FENV_ROOT/version" err; then exit 1; fi
done

# Refuse ambiguous binary selections before detaching anything. Uninstall
# checks the global setting and nearest project even with a shell override.
printf '3.2\0009.3\n' > damaged
for file in "$FENV_ROOT/version" "$PWD/.flutter-version"; do
  fenv global "$other"
  fenv local "$other"
  cp damaged "$file"
  FENV_VERSION=system reject "invalid Flutter version in $file: NUL byte" --force "$version"
  cmp damaged "$file"
  [[ -x $sdk/bin/flutter && -x $sdk/bin/dart && ! -e $pending ]]
done
# Ordinary nonmatching text stays advisory, and a nearer project wins.
mkdir nested
(cd nested && fenv local "$other" && reject 'requires confirmation' "$version")
if grep -Fq 'NUL byte' nested/err; then exit 1; fi
printf 'invalid\n' > .flutter-version
reject 'requires confirmation' "$version"

# Do not turn an unreadable regular file into permission to remove the SDK,
# even with --force and a valid project override.
printf '%s\r\n' "$version" > "$FENV_ROOT/version"
fenv local "$other"
chmod 000 "$FENV_ROOT/version"
if [[ ! -r $FENV_ROOT/version ]]; then
  reject "cannot read version file: $FENV_ROOT/version" --force "$version"
  [[ -x $sdk/bin/flutter && -x $sdk/bin/dart && ! -e $pending ]]
fi
chmod 600 "$FENV_ROOT/version"
fenv global "$version"
fenv local "$version"
touch "$sdk/bin/cache/partial.bin"
ln -s "$versions/$other" "$sdk/bin/cache/linked-sdk"
chmod a-w "$sdk/bin/cache"
if [[ ! -w $sdk/bin/cache ]]; then
  # A recursive removal may have deleted some launchers already. The
  # remainder must be visible in the error, never restored as an SDK.
  reject "fenv uninstall --cleanup $version" --force "$version"
  grep -Fq "$pending" err
  [[ ! -e $sdk && -f $pending/sdk/bin/cache/partial.bin && ! -w $pending/sdk/bin/cache ]]
  [[ $(fenv versions) == "  $other" ]]
  reject 'cleanup pending' --force "$version"
  reject 'confirmation' --cleanup "$version"
  reject 'cleanup pending' --cleanup --force "$version"

  # A repair must not uninstall a fresh copy of the same version.
  make_sdk "$sdk" new
  chmod u+w "$pending/sdk/bin/cache"
  reject 'cleanup pending' --force "$version"
  fenv uninstall --force --cleanup "$version"
  [[ ! -e $pending && $(fenv exec flutter) == new ]]
  reject 'no pending uninstall' --cleanup -f "$version"
  [[ $(fenv exec dart) == new ]]
else
  chmod u+w "$sdk/bin/cache"
  printf 'Skipped read-only cache check: user can still write\n' >&2
fi

# Simulate a partial I/O failure even when running as a privileged user.
# Only the detached payload should be targeted, and never twice on exit.
mkdir tools
cat >tools/rm <<'MOCK'
#!/usr/bin/env bash
if [[ ${!#} == "$FENV_ROOT/versions/.uninstall-3.29.3/sdk" ]]; then
  printf 'called\n' >>"$HOME/attempts"
  /bin/rm -f -- "${!#}/bin/flutter"
  exit 1
fi
exec /bin/rm "$@"
MOCK
chmod +x tools/rm
PATH="$temp/tools:$PATH" reject 'cleanup pending' -f "$version"
[[ $(<"$HOME/attempts") == called && ! -e $sdk && -e $pending/sdk/bin/dart ]]
cp damaged "$FENV_ROOT/version"
fenv uninstall --cleanup -f "$version"
cmp damaged "$FENV_ROOT/version"
fenv global "$version"
[[ ! -e $pending && ! -e $sdk ]]
make_sdk "$sdk" final

# Never claim an unmarked directory or follow a link to another location.
ln -s "$versions/$other" "$pending"
reject 'unrecognized' --cleanup --force "$version"
[[ -L $pending ]]
rm "$pending"
mkdir "$pending"
reject 'unrecognized' --force "$version"
printf '%s\n' "$other" > "$pending/.fenv-uninstall"
reject 'unrecognized' --force --cleanup "$version"
rm "$pending/.fenv-uninstall"
rmdir "$pending"
fenv uninstall -f "$version"
[[ ! -e $sdk && ! -e $pending && -d $versions/.uninstall.legacy/sdk ]]
[[ $(fenv global) == "$version" && $(fenv local) == "$version" ]]
[[ $(FENV_VERSION=$other fenv exec flutter) == other ]]
printf 'Uninstall recovery checks passed\n'
