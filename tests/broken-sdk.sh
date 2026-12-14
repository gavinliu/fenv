#!/usr/bin/env bash
set -euo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
cd "$temp"
export HOME="$temp/home" FENV_ROOT="$temp/sdk cache" FLUTTER_BUILD_DEFINITIONS="$temp/defs"
export GIT_CONFIG_GLOBAL="$HOME/.gitconfig" GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
export PATH="$repo/bin:$temp/tools:$PATH"
unset FENV_VERSION
mkdir -p "$HOME" "$temp/tools" "$FLUTTER_BUILD_DEFINITIONS" source/bin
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
  if [[ -n ${REPAIR_TARGET:-} ]]; then
    [[ -f $REPAIR_LOCK/pid && -f $REPAIR_TARGET/keep-me ]]
    case "${SETUP_ACTION:-}" in
      fail) echo 'setup failed in stage' >&2; exit 4 ;;
      lose-launcher) chmod -x bin/dart ;;
      change-origin) git config remote.origin.url https://mirror.invalid/other.git ;;
      interrupt) kill -TERM "$(cat "$REPAIR_LOCK/pid")" ;;
    esac
  fi
  printf 'ok\n' > bin/initialized
else
  echo 'sdk-ready'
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
  [[ ! -e $lock ]]
  [[ -z $(find "$parent" -name '.install.*' -print 2>/dev/null) ]]
}
unchanged() {
  [[ -f "$sdk/keep-me" && ! -e "$sdk/bin/dart" && ! -L "$sdk/bin/dart" ]]
  [[ $(cat "$sdk/keep-me") == precious && $(git -C "$sdk" rev-parse HEAD) == "$pin" ]]
  [[ $(fenv local) == "$version" && $(fenv global) == "$other" ]]
  [[ $(cat "$parent/$other/note") == untouched && ! -e $lock ]]
}

fenv install "$other"
echo untouched > "$parent/$other/note"
fenv local "$version"
fenv global "$other"
reject 'usage: fenv install --repair' fenv install --repair
reject 'usage: fenv install --repair' fenv install --repair system
reject 'usage: fenv install --repair' fenv install --repair "$version" extra
reject 'invalid Flutter version' fenv install --repair latest
reject 'is not installed' fenv install --repair "$version"
[[ ! -e $sdk ]]
mkdir "$sdk"
echo 'not an SDK' > "$sdk/user-file"
reject 'standalone Git SDK' fenv install --repair "$version"
[[ $(cat "$sdk/user-file") == 'not an SDK' ]]
mv "$sdk" irregular
ln -s "$parent/$other" "$sdk"
reject 'standalone Git SDK' fenv install --repair "$version"
[[ -L $sdk ]]
unlink "$sdk"

fenv install "$version"
reject 'both launchers are executable' fenv install --repair "$version"
ln -s "$FENV_ROOT" linked-root
reject 'redirected SDK root' env FENV_ROOT="$temp/linked-root///" fenv install --repair "$version"
echo precious > "$sdk/keep-me"
mv "$sdk/bin" original-bin
ln -s "$temp/original-bin" "$sdk/bin"
reject 'standalone Git SDK' fenv install --repair "$version"
[[ -L $sdk/bin ]]
unlink "$sdk/bin"
mv original-bin "$sdk/bin"
mv "$sdk/bin/dart" intact-dart
ln -s "$temp/intact-dart" "$sdk/bin/dart"
reject 'standalone Git SDK' fenv install --repair "$version"
[[ -L $sdk/bin/dart ]]
unlink "$sdk/bin/dart"
reject 'incomplete SDK directory already exists' fenv install "$version"
grep -Fq -- "fenv install --repair $version" err
mkdir -p "$parent/not-a-version/.git"
[[ $(fenv --complete install --repair) == "$version" ]]
git -C "$sdk" worktree add -q --detach "$temp/linked-checkout" HEAD
reject 'standalone Git SDK' fenv install --repair "$version"
[[ -f linked-checkout/.git && -x linked-checkout/bin/dart ]]
git -C "$sdk" worktree remove "$temp/linked-checkout"
git -C "$sdk" config remote.origin.url https://mirror.invalid/other.git
reject 'Git origin differs' fenv install --repair "$version"
git -C "$sdk" config remote.origin.url "file://$temp/source"
unchanged

# A moved tag, failed host setup, interruption and invalid initialized trees
# must not touch the installed copy or the selection files.
export REPAIR_TARGET=$sdk REPAIR_LOCK=$lock
git -C source -c user.name=test -c user.email=test@example.invalid commit --allow-empty -qm moved
git -C source tag -f "$version" >/dev/null
reject "expected $pin" fenv install --repair "$version"
git -C source tag -f "$version" "$pin" >/dev/null
unchanged
reject 'setup failed in stage' env SETUP_ACTION=fail fenv install --repair "$version"
unchanged
reject 'missing an executable launcher' env SETUP_ACTION=lose-launcher fenv install --repair "$version"
unchanged
reject 'Git origin differs' env SETUP_ACTION=change-origin fenv install --repair "$version"
unchanged
status=0
SETUP_ACTION=interrupt fenv install --repair "$version" >out 2>err || status=$?
[[ $status == 143 ]]
unchanged
[[ -z $(find "$parent" -name '*.backup.*' -print) ]]

# Inject faults only between the two renames, while the same lock is held.
export REAL_MV
REAL_MV=$(command -v mv)
cat > tools/mv <<'MV'
#!/usr/bin/env bash
set -eu
if [[ $1 == -- && $3 == "$REPAIR_TARGET" ]]; then
  [[ -f $REPAIR_LOCK/pid ]]
  case "$2" in
    */.install.*/flutter)
      case "${MOVE_ACTION:-}" in
        fail) exit 8 ;;
        occupy) mkdir "$3"; echo foreign > "$3/foreign" ;;
      esac ;;
  esac
fi
"$REAL_MV" "$@"
if [[ $1 == -- && $2 == "$REPAIR_TARGET" && ${MOVE_ACTION:-} == interrupt ]]; then
  kill -TERM "$(cat "$REPAIR_LOCK/pid")"
fi
MV
chmod +x tools/mv
reject 'Original SDK restored at:' env MOVE_ACTION=fail fenv install --repair "$version"
unchanged
reject 'Original SDK restored at:' env MOVE_ACTION=interrupt fenv install --repair "$version"
unchanged
reject 'Could not restore automatically' env MOVE_ACTION=occupy fenv install --repair "$version"
backup=$(sed -n 's/^.*Original SDK preserved at: //p' err)
[[ $backup == "$parent/.$version.backup."*/sdk && $(cat "$backup/keep-me") == precious ]]
[[ $(cat "$sdk/foreign") == foreign && ! -e $sdk/flutter ]]
"$REAL_MV" "$sdk" occupied
"$REAL_MV" "$backup" "$sdk"
unchanged

fenv install --repair "$version" >out
backup=$(sed -n 's/^Original SDK preserved at: //p' out)
[[ $backup == "$parent/.$version.backup."*/sdk && $(cat "$backup/keep-me") == precious ]]
[[ ! -e $backup/bin/dart && ! -e $sdk/keep-me && -x $sdk/bin/flutter && -x $sdk/bin/dart ]]
[[ $(cat "$sdk/bin/initialized") == ok && $(git -C "$sdk" rev-parse HEAD) == "$pin" ]]
[[ $(fenv local) == "$version" && $(fenv global) == "$other" && $(cat "$parent/$other/note") == untouched ]]
[[ $(fenv exec flutter) == sdk-ready && ! -e $lock && -z $(fenv --complete install --repair) ]]
[[ $(fenv install "$version") == "Flutter $version is already installed" ]]
# A matching checkout with both launchers gone is still recoverable.
first_backup=$backup
"$REAL_MV" "$sdk/bin" damaged-bin
echo second > "$sdk/keep-me"
fenv install --repair "$version" >out
backup=$(sed -n 's/^Original SDK preserved at: //p' out)
[[ $backup != "$first_backup" && $(cat "$first_backup/keep-me") == precious ]]
[[ $(cat "$backup/keep-me") == second && ! -e $backup/bin ]]
[[ -x $sdk/bin/flutter && -x $sdk/bin/dart && ! -e $lock ]]
printf 'Broken SDK repair checks passed\n'
