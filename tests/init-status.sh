#!/usr/bin/env bash
set -eu

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
temp=$(cd -- "$temp" && pwd -P)
trap 'rm -rf -- "$temp"' EXIT

for shell in bash zsh; do
  shell_path=$(command -v "$shell") || continue
  # Exercise exactly the recommended startup line. Never eval arbitrary Markdown.
  printf -v setup 'fenv_init_script="$(fenv init %s)" && eval "$fenv_init_script" && unset fenv_init_script' "$shell"
  for doc in README.md README.zh.md; do
    grep -Fxq "$setup" "$repo/$doc" || { echo "Check $shell initialization in $doc" >&2; exit 1; }
  done
  mkdir "$temp/$shell"
  env -i HOME="$temp/$shell" PATH="$repo/bin:/usr/bin:/bin" "$shell_path" -f -s -- "$shell" "$setup" <<'CHECK'
set -eu
cd "$HOME"
shell=$1
setup=$2
original=$PATH
export FENV_ROOT="$HOME/sdk cache"

reject_init() {
  rc=0
  fenv init "$shell" >out 2>err || rc=$?
  [[ $rc != 0 && ! -s out && -s err ]] || exit 1
  # The old idiom hid this error: eval of empty stdout succeeds.
  eval "$(fenv init "$shell" 2>/dev/null)" || exit 1
  fenv_init_script='stale=1'
  actual=0
  eval "$setup" >out 2>setup.err || actual=$?
  [[ $actual == "$rc" && ! -s out && -z ${stale-} ]] || exit 1
  cmp err setup.err
  [[ $PATH == "$original" && -z ${_FENV_SHIMS-} && ! -e "$FENV_ROOT/shims" ]] || exit 1
}

# A non-directory works even as root. Test actual permission denial where enforced.
: > "$FENV_ROOT"
reject_init
rm "$FENV_ROOT"
mkdir "$FENV_ROOT"
chmod 555 "$FENV_ROOT"
if [[ ! -w $FENV_ROOT ]]; then reject_init; fi
chmod 755 "$FENV_ROOT"

# A failed generator must never execute even partial output.
(
  fenv() { printf 'partial=1\n'; return 42; }
  rc=0
  eval "$setup" || rc=$?
  [[ $rc == 42 && -z ${partial-} && $PATH == "$original" ]] || exit 1
  # A build script should stop before it can run an unintended system SDK.
  rc=0
  ( eval "$setup" || exit $?; : >continued ) || rc=$?
  [[ $rc == 42 && ! -e continued ]] || exit 1
)

# Correcting the directory lets the same shell initialize and reinitialize.
for attempt in 1 2; do
  eval "$setup" || exit 1
  [[ $PATH == "$FENV_ROOT/shims:$original" && -z ${fenv_init_script+x} ]] || exit 1
  for tool in flutter dart; do
    [[ $(command -v "$tool") == "$FENV_ROOT/shims/$tool" ]] || exit 1
  done
done
echo "$shell: init failure status, guarded eval and retry passed"
CHECK
done
