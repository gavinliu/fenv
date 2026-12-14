#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
export HOME="$temp/home" FENV_ROOT="$temp/sdk cache"
export GIT_CONFIG_GLOBAL="$HOME/.gitconfig" GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
export FLUTTER_BUILD_DEFINITIONS="$temp/share/flutter-build" PATH="$repo/bin:$PATH"
unset FENV_VERSION
mkdir -p "$HOME" "$temp/tools" "$FLUTTER_BUILD_DEFINITIONS"
cp "$repo/tools/update-definitions" "$temp/tools/"
cd "$temp"
catalog=$FLUTTER_BUILD_DEFINITIONS/versions.tsv
up=https://github.com/flutter/flutter.git
oh=https://gitcode.com/CPF-Flutter/flutter_flutter.git

make_sdk() {
  local name=$1 url=$2 tag=$3
  git init -q "$name"
  git -C "$name" config user.name 'fenv test'
  git -C "$name" config user.email 'fenv@example.invalid'
  mkdir "$name/bin"
  printf '#!/bin/sh\necho %s\n' "$name" > "$name/bin/flutter"
  cp "$name/bin/flutter" "$name/bin/dart"
  chmod +x "$name/bin/"*
  git -C "$name" add bin
  git -C "$name" commit -qm fixture
  git -C "$name" tag -am "$tag" "$tag"
  git config --file "$GIT_CONFIG_GLOBAL" "url.file://$temp/$name.insteadOf" "$url"
}

generate() { tools/update-definitions upstream.tags ohos.tags; }
refuse_refresh() {
  if generate >out 2>err; then echo "Accepted bad update: $1" >&2; exit 1; fi
  grep -Fq -- "$1" err
  cmp saved.tsv "$catalog"
}
refuse_cli() {
  local expected=$1
  shift
  if "$@" >out 2>err; then echo "Accepted bad catalog: $*" >&2; exit 1; fi
  grep -Fq -- "$expected" err
  [[ ! -s out ]]
}

make_sdk upstream "$up" 3.10.0
make_sdk ohos "$oh" 3.10.0-ohos-1.0.0
a=$(git -C upstream rev-parse HEAD)
b=$(git -C ohos rev-parse HEAD)
git -C upstream tag 3.9.0
git -C upstream tag 3.11.0-0.1.pre
git ls-remote --tags upstream > upstream.tags
git ls-remote --tags ohos > ohos.tags
generate
[[ $(wc -l < "$catalog") -eq 4 ]]
grep -Fxq "$(printf '3.10.0\t%s\t%s' "$up" "$a")" "$catalog"
grep -Fxq "$(printf '3.10.0-ohos-1.0.0\t%s\t%s' "$oh" "$b")" "$catalog"
cp "$catalog" saved.tsv
# A peeled entry may arrive before or after the tag object.
LC_ALL=C sort -r -k2 upstream.tags > reversed
tools/update-definitions reversed ohos.tags
cmp saved.tsv "$catalog"
git -C ohos tag 3.9.0+ohos
git ls-remote --tags ohos > ohos.tags
generate
[[ $(wc -l < "$catalog") -eq 5 ]]
grep -Fvx -f saved.tsv "$catalog" > added
[[ $(cat added) == "$(printf '3.9.0+ohos\t%s\t%s' "$oh" "$b")" ]]
cp "$catalog" saved.tsv
cp upstream.tags up.ok
cp ohos.tags oh.ok

# Both lists can be nonempty yet incomplete. Fail without publishing any rows.
grep -v '3.9.0$' up.ok > upstream.tags
printf '%s\trefs/tags/3.12.0\n' "$a" >> upstream.tags
refuse_refresh 'missing published tag: 3.9.0'
grep -Fq -- "- $up $a" err
grep -Fq -- '+ (absent)' err
sed "s/^$a.*refs\/tags\/3.9.0$/$b refs\/tags\/3.9.0/" up.ok > upstream.tags
refuse_refresh 'source or commit changed: 3.9.0'
grep -Fq -- "- $up $a" err
grep -Fq -- "+ $up $b" err
cp up.ok upstream.tags
printf '%s\trefs/tags/3.9.0\n' "$b" >> upstream.tags
refuse_refresh 'conflicting tag refs'
cp up.ok upstream.tags
printf '%s\trefs/tags/3.9.0+ohos\n' "$b" >> upstream.tags
refuse_refresh 'ambiguous tag: 3.9.0+ohos'
grep -Fq -- "$up $b" err
grep -Fq -- "$oh $b" err
grep -v '3.9.0+ohos$' oh.ok > ohos.tags
refuse_refresh 'source or commit changed: 3.9.0+ohos'
: > ohos.tags
refuse_refresh 'No ohos version tags'
cp oh.ok ohos.tags
cp up.ok upstream.tags
generate
cmp saved.tsv "$catalog"
printf 'Catalog refresh checks passed\n'

# Real CLI, two distinct local Git remotes and annotated tags, no network.
[[ $(fenv latest) == 3.10.0 ]]
[[ $(fenv latest --source ohos) == 3.10.0-ohos-1.0.0 ]]
fenv install --list > releases
grep -Fxq $'3.10.0\tFlutter' releases
grep -Fxq $'3.10.0-ohos-1.0.0\tCPF-Flutter' releases
fenv install 3.9.0
[[ $(git -C "$FENV_ROOT/versions/3.9.0" rev-parse HEAD) == "$a" ]]
fenv install latest --source flutter
fenv install latest --source ohos
[[ $(git -C "$FENV_ROOT/versions/3.10.0" rev-parse HEAD) == "$a" ]]
[[ $(git -C "$FENV_ROOT/versions/3.10.0-ohos-1.0.0" rev-parse HEAD) == "$b" ]]
[[ $(FENV_VERSION=3.10.0 fenv exec flutter) == upstream ]]
[[ $(FENV_VERSION=3.10.0-ohos-1.0.0 fenv exec flutter) == ohos ]]

# Never first-match, even when a cache exists or a source filter hides a row.
printf '3.10.0\t%s\t%s\n' "$oh" "$b" > other
for order in first last; do
  if [[ $order == first ]]; then cat other saved.tsv; else cat saved.tsv other; fi > "$catalog"
  refuse_cli 'ambiguous Flutter version' fenv install 3.10.0
  refuse_cli 'ambiguous Flutter version' fenv install latest --source flutter
  refuse_cli 'ambiguous Flutter version' fenv latest --source ohos
  refuse_cli 'ambiguous Flutter version' fenv install --list-all
  refuse_cli 'ambiguous Flutter version' fenv local latest
  refuse_cli 'ambiguous Flutter version' flutter-build 3.10.0 "$temp/new"
  [[ ! -e .flutter-version && ! -e new ]]
done
cat saved.tsv saved.tsv > "$catalog"
refuse_cli 'ambiguous Flutter version' fenv install latest
export FENV_ROOT="$temp/not-installed"
printf '3.10.0\t%s\n' "$up" > "$catalog"
refuse_cli 'invalid version definition' fenv install latest
printf '3.10.0\thttps:///missing-host\t%s\n' "$a" > "$catalog"
refuse_cli 'invalid repository URL' fenv install --list
printf '3.10.0\t%s\tbad\n' "$up" > "$catalog"
refuse_cli 'invalid Git commit' fenv install 3.10.0
[[ ! -e $FENV_ROOT ]]
printf '3.10.0\t%s\t%s\n' "$up" "$b" > "$catalog"
if fenv install latest --source flutter >out 2>err; then exit 1; fi
grep -Fq -- "resolved to $a; expected $b" err
[[ ! -e $FENV_ROOT/versions/3.10.0 ]]
printf 'Catalog selection checks passed\n'
