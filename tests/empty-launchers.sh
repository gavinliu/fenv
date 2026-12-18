#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
source "$repo/tests/lib/git-fixture-env.sh"
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
cd "$temp"
export HOME="$temp/home" FENV_ROOT="$temp/sdk cache" FLUTTER_BUILD_DEFINITIONS="$temp"
export PATH="$repo/bin:$temp/fallback:$PATH" FENV_VERSION=3.10.0
unset TRUNCATE_ON_INIT
versions=$FENV_ROOT/versions
sdk=$versions/$FENV_VERSION
mkdir -p "$HOME" fallback
fenv init bash >/dev/null

pin() {
  git -C source add -A
  git -C source -c user.name=test -c user.email=test@example.invalid commit -qm fixture
  git -C source tag -f "$FENV_VERSION" >/dev/null
  printf '%s\tfile://%s/source\t%s\n' "$FENV_VERSION" "$temp" "$(git -C source rev-parse HEAD)" > versions.tsv
}

reject() {
  local reason=$1
  shift
  if "$@" >out 2>err; then echo "Unexpected success: $*" >&2; exit 1; fi
  grep -Fq -- "$reason" err || { cat err >&2; exit 1; }
  [[ ! -e $versions/.$FENV_VERSION.lock && -z $(find "$versions" -name '.install.*' -print) ]]
}

cat > launcher <<'SDK'
#!/bin/sh
if [ "${1:-}" = --version ]; then
  echo init >> "$HOME/marker"
  if [ -n "${TRUNCATE_ON_INIT:-}" ]; then : > "bin/$TRUNCATE_ON_INIT"; fi
else
  echo ready
fi
SDK
chmod +x launcher
git init -q source
mkdir -p source/bin source/tools
for tool in flutter dart; do
  cp launcher "source/bin/$tool"
  cp launcher "fallback/$tool"
done

for layout in file link; do
  if [[ $layout == link ]]; then
    for tool in flutter dart; do
      mv "source/bin/$tool" "source/tools/$tool"
      ln -s "../tools/$tool" "source/bin/$tool"
    done
  fi
  for tool in flutter dart; do
    # Truncation preserves the executable bit and follows the tracked link.
    : > "source/bin/$tool"
    pin
    reject 'checkout does not contain' fenv install
    [[ ! -e $sdk && ! -e $HOME/marker ]]

    # A healthy second PATH entry must not silently replace the empty one.
    (
      export PATH="$temp/source/bin:$PATH" FENV_VERSION=system
      reject 'empty launcher on PATH' fenv which "$tool"
      reject 'empty launcher on PATH' fenv exec "$tool"
      reject 'empty launcher on PATH' "$FENV_ROOT/shims/$tool"
      [[ $(fenv exec printf ok) == ok ]]
    )

    cat launcher > "source/bin/$tool"
    pin
    reject 'initialization left invalid' env TRUNCATE_ON_INIT="$tool" fenv install
    [[ ! -e $sdk && $(cat "$HOME/marker") == init ]]
    unlink "$HOME/marker"

    fenv install
    echo keep > "$sdk/note"
    : > "$sdk/bin/$tool"
    reject 'nonempty regular SDK executables' fenv install
    reject 'is not installed' fenv which "$tool"
    reject 'is not installed' fenv exec "$tool"
    reject 'is not installed' "$FENV_ROOT/shims/$tool"
    reject 'is not installed' fenv prefix
    [[ -z $(fenv versions) && $(fenv --complete prefix) == system ]]
    [[ $(cat "$sdk/note") == keep && -x $sdk/bin/$tool && ! -s $sdk/bin/$tool ]]
    cat launcher > "$sdk/bin/$tool"
    [[ $(fenv install) == "Flutter $FENV_VERSION is already installed" ]]
    [[ $(cat "$HOME/marker") == init && $("$FENV_ROOT/shims/$tool") == ready ]]
    fenv uninstall --force "$FENV_VERSION"
    unlink "$HOME/marker"
  done
done

# Some Bash versions return a non-executable PATH entry from type -P.
# Compare with the same shell's native exec; permission failures do not
# have the same exit status on all supported Bash versions.
mkdir isolated
for cmd in bash dirname; do ln -s "$(command -v "$cmd")" "isolated/$cmd"; done
cat > native-exec <<'BASH'
#!/usr/bin/env bash
set -e
exec "$@"
BASH
chmod +x native-exec
for tool in flutter dart; do
  : > "isolated/$tool"
  chmod 644 "isolated/$tool"
  for reason in 'Permission denied' 'not found'; do
    native=0 status=0
    LC_ALL=C PATH="$temp/isolated" ./native-exec "$tool" >native-out 2>native-err || native=$?
    LC_ALL=C PATH="$temp/isolated" FENV_VERSION=system "$repo/bin/fenv" exec "$tool" >out 2>err || status=$?
    [[ $native != 0 && $status == "$native" && ! -s native-out && ! -s out ]] &&
      grep -Fq "$reason" native-err && grep -Fq "$reason" err || {
        printf '%s: expected native status %s, got %s\n' "$tool" "$native" "$status" >&2
        cat native-err err >&2
        exit 1
      }
    if [[ $reason == 'Permission denied' ]]; then unlink "isolated/$tool"; fi
  done
done
printf 'Empty launcher checks passed\n'
