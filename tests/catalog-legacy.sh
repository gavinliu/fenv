#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
source "$repo/tests/lib/git-fixture-env.sh"
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
cd "$temp"
export HOME="$temp/home" FENV_ROOT="$temp/cache" PATH="$repo/bin:$PATH"
export GIT_CONFIG_GLOBAL="$HOME/.gitconfig" LC_ALL=C
unset FENV_VERSION FLUTTER_BUILD_DEFINITIONS
mkdir "$HOME"
up=https://github.com/flutter/flutter.git
catalog=$repo/share/flutter-build/versions.tsv
legacy=$repo/share/flutter-build/no-dart.tsv

# Keep the verified pins in the published catalog and its two-column output.
grep -Fxf "$legacy" "$catalog" > matches
cmp "$legacy" matches
fenv install --list > stable
fenv install --list-all > all
grep -Fxq $'1.17.5\tFlutter' stable
grep -Fxq $'1.19.0-1.0.pre\tFlutter' all
fenv --complete install > candidates
cut -f1 "$legacy" > old
if grep -Fxf old candidates; then exit 1; fi
for name in 1.19.0-2.0.pre 1.20.0 3.29.3 3.41.10-ohos-1.0.1; do
  grep -Fxq "$name" candidates
done
# Selection may refer to a manually supplied SDK, not an install request.
for scope in local global; do
  fenv --complete "$scope" > selectable
  grep -Fxq 1.17.5 selectable
done

refuse() {
  if "$@" >out 2>err; then echo "Expected refusal: $*" >&2; exit 1; fi
  grep -Fq 'bin/dart' err
  grep -Fq 'system' err
  [[ ! -s out && ! -e $FENV_ROOT && ! -e direct ]]
}
for name in 0.0.6 1.17.0 1.17.0-3.4.pre 1.17.5 1.19.0-1.0.pre; do
  refuse fenv install "$name"
done
refuse flutter-build 1.17.5 direct
echo 1.17.5 > .flutter-version
refuse fenv install

# Even a copied historical catalog must get an actionable diagnosis. A
# different tag, source or commit is not evidence of the same limitation.
export FLUTTER_BUILD_DEFINITIONS=$temp
awk '$1 == "1.17.5"' "$catalog" > versions.tsv
[[ $(fenv latest) == 1.17.5 ]]
refuse fenv install latest
pin=$(cut -f3 versions.tsv)
printf '1.17.5\tfile:///other\t%s\n1.17.5-test\t%s\t%s\n' "$pin" "$up" "$pin" > versions.tsv
fenv --complete install > candidates
grep -Fxq 1.17.5 candidates
grep -Fxq 1.17.5-test candidates

git init -q sdk
mkdir sdk/bin
printf '#!/bin/sh\necho fixture\n' > sdk/bin/flutter
cp sdk/bin/flutter sdk/bin/dart
chmod +x sdk/bin/*
git -C sdk add bin
git -C sdk -c user.name=fenv -c user.email=test@example.invalid commit -qm fixture
git -C sdk tag 1.17.5
git config --file "$GIT_CONFIG_GLOBAL" "url.file://$temp/sdk.insteadOf" "$up"
printf '1.17.5\t%s\t%s\n' "$up" "$(git -C sdk rev-parse HEAD)" > versions.tsv
fenv install
[[ $(fenv install latest) == 'Flutter 1.17.5 is already installed' ]]
[[ $(fenv exec dart) == fixture ]]
printf 'Historical release catalog checks passed\n'
