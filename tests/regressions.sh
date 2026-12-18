#!/usr/bin/env bash
set -eu

tests=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
# Exercise the stock macOS shell and awk, even on a Homebrew-equipped runner.
if [[ $OSTYPE == darwin* ]]; then
  export PATH="/bin:/usr/bin:/usr/sbin:/sbin:$PATH"
  [[ $(command -v awk) == /usr/bin/awk && $(command -v bash) == /bin/bash ]] ||
    { echo 'Expected /usr/bin/awk and /bin/bash on macOS.' >&2; exit 1; }
fi
printf 'Using %s and %s\n' "$(command -v bash)" "$(command -v awk)"
for shell in bash zsh; do
  if ! command -v "$shell" >/dev/null; then
    printf 'The full regression suite requires %s.\n' "$shell" >&2
    exit 1
  fi
done

# Keep Git fixtures offline. Use physical temp paths on macOS as well as Linux.
source "$tests/lib/git-fixture-env.sh"
TMPDIR=$(cd -- "${TMPDIR:-/tmp}" && pwd -P)
export TMPDIR

result=0
for suite in smoke.sh init-status.sh path-shims.sh system-prefix.sh catalog-source.sh catalog-legacy.sh sdk-identity.sh \
             sdk-remote-name.sh sdk-git-environment.sh sdk-lock.sh uninstall-recovery.sh broken-sdk.sh \
             sdk-launchers.sh empty-launchers.sh version-write.sh version-diagnostics.sh version-inventory.sh; do
  printf '\nRunning %s\n' "$suite"
  if ! bash "$tests/$suite"; then
    printf 'FAILED: %s\n' "$suite" >&2
    result=1
  fi
done
exit "$result"
