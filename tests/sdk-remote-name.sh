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
mkdir -p "$HOME" "$FLUTTER_BUILD_DEFINITIONS"

official=https://github.com/flutter/flutter.git
ohos=https://gitcode.com/CPF-Flutter/flutter_flutter.git
fixture() {
  local label=$1 version=$2 url=$3 directory=$temp/$1
  git init -q "$directory"
  mkdir "$directory/bin"
  cat > "$directory/bin/flutter" <<'SDK'
#!/usr/bin/env bash
if [[ ${1:-} == --version ]]; then printf 'setup\n' >> "$SETUPS"; fi
SDK
  cp "$directory/bin/flutter" "$directory/bin/dart"
  chmod +x "$directory"/bin/*
  git -C "$directory" add bin
  git -C "$directory" -c user.name=test -c user.email=test@example.invalid commit -qm "fixture $label"
  git -C "$directory" tag "$version"
  git config --global "url.file://$directory.insteadOf" "$url"
  printf '%s\t%s\t%s\n' "$version" "$url" "$(git -C "$directory" rev-parse HEAD)" >> "$FLUTTER_BUILD_DEFINITIONS/versions.tsv"
}
fail() { printf '%s\n' "$*" >&2; exit 1; }
reject() {
  local diagnostic=$1
  shift
  if "$@" >out 2>err; then fail "Incorrectly reused SDK: $*"; fi
  grep -Fq "$diagnostic" err || { cat err >&2; fail "Missing diagnostic: $diagnostic"; }
  if grep -Fq 'private-url-marker' out err; then fail 'Source URL leaked'; fi
  [[ ! -s out ]] || fail "SDK status emitted on failure"
}
installed() {
  local version=$1
  shift
  [[ $("$@") == "Flutter $version is already installed" ]] || fail "Expected cached SDK reuse: $*"
}

version=3.29.3
ohos_version=3.41.10-ohos-1.0.1
fixture flutter "$version" "$official"
fixture ohos "$ohos_version" "$ohos"
git config --global clone.defaultRemoteName upstream

# New installs normalize only fenv's cache; no edits to the caller's config.
fenv install "$version"
installed "$version" fenv install "$version"
installed "$version" fenv install latest --source flutter
fenv install latest --source ohos
installed "$ohos_version" fenv install "$ohos_version"
direct=$temp/direct
flutter-build "$ohos_version" "$direct"
installed "$ohos_version" flutter-build "$ohos_version" "$direct"
[[ $(git -C "$FENV_ROOT/versions/$version" config --local --get remote.origin.url) == "$official" ]]
[[ $(git -C "$direct" config --local --get remote.origin.url) == "$ohos" ]]
[[ $(git config --global clone.defaultRemoteName) == upstream ]]
[[ $(wc -l < "$SETUPS" | tr -d ' ') == 3 ]]

# Simulate actual legacy cache state using git clone with the prior remote names.
git -c advice.detachedHead=false clone -q --origin upstream --branch "$version" -- "$official" "$temp/legacy"
git -c advice.detachedHead=false clone -q --origin vendor.sdk --branch "$ohos_version" -- "$ohos" "$temp/legacy-ohos"
cp "$temp/legacy/.git/config" initial-config
mv flutter flutter-offline
mv ohos ohos-offline
installed "$version" flutter-build "$version" "$temp/legacy"
installed "$ohos_version" flutter-build "$ohos_version" "$temp/legacy-ohos"
cmp "$temp/legacy/.git/config" initial-config
[[ $(wc -l < "$SETUPS" | tr -d ' ') == 3 ]]

# Origin stays authoritative even with another matching fetch URL.
git -C legacy config remote.origin.url https://example.invalid/private-url-marker
reject 'Git origin differs' flutter-build "$version" "$temp/legacy"
git -C legacy config remote.origin.url "$official"
installed "$version" flutter-build "$version" "$temp/legacy"
git -C legacy config --remove-section remote.origin
git -C legacy config remote.mirror.url "$official"
reject 'single custom remote' flutter-build "$version" "$temp/legacy"
git -C legacy config --remove-section remote.mirror
git -C legacy config remote.mirror.fetch '+refs/heads/*:refs/remotes/mirror/*'
reject 'single custom remote' flutter-build "$version" "$temp/legacy"
git -C legacy config --remove-section remote.mirror
git -C legacy config --add remote.upstream.url "$official"
reject 'single custom remote' flutter-build "$version" "$temp/legacy"
git -C legacy config --unset-all remote.upstream.url
git config --global remote.upstream.url "$official"
reject 'single custom remote' flutter-build "$version" "$temp/legacy"
git -C legacy config remote.upstream.url ""
reject 'single custom remote' flutter-build "$version" "$temp/legacy"
git -C legacy config remote.upstream.url https://example.invalid/private-url-marker
reject 'Git remote differs' flutter-build "$version" "$temp/legacy"
cp initial-config legacy/.git/config

pin=$(git -C flutter-offline rev-parse HEAD)
git -C legacy -c user.name=test -c user.email=test@example.invalid commit --allow-empty -qm 'different commit'
moved=$(git -C legacy rev-parse HEAD)
reject "expected commit $pin, found $moved" flutter-build "$version" "$temp/legacy"
[[ $(git -C legacy rev-parse HEAD) == "$moved" && $(wc -l < "$SETUPS" | tr -d ' ') == 3 ]]
printf 'SDK remote-name checks passed\n'
