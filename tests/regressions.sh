#!/usr/bin/env bash
set -eu

tests=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
for shell in bash zsh; do
  if ! command -v "$shell" >/dev/null; then
    printf 'The full regression suite requires %s.\n' "$shell" >&2
    exit 1
  fi
done

# Keep Git fixtures offline. Use physical temp paths on macOS as well as Linux.
export GIT_ALLOW_PROTOCOL=file
TMPDIR=$(cd -- "${TMPDIR:-/tmp}" && pwd -P)
export TMPDIR

result=0
for suite in smoke.sh path-shims.sh catalog-source.sh sdk-identity.sh \
             sdk-lock.sh broken-sdk.sh version-write.sh version-diagnostics.sh; do
  printf '\nRunning %s\n' "$suite"
  if ! bash "$tests/$suite"; then
    printf 'FAILED: %s\n' "$suite" >&2
    result=1
  fi
done
exit "$result"
