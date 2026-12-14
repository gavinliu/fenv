#!/usr/bin/env bash
set -eu

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
temp=$(mktemp -d)
temp=$(cd -- "$temp" && pwd -P)
trap 'rm -rf -- "$temp"' EXIT
export FENV_ROOT="$temp/sdk cache" FENV_VERSION=1.2.3 HOME="$temp/home"
unset FLUTTER_BUILD_DEFINITIONS
export tools="$temp/system sdk"
mkdir -p "$FENV_ROOT/versions/$FENV_VERSION/bin" "$tools" "$HOME"
cd "$HOME"
for tool in flutter dart; do
  managed=$FENV_ROOT/versions/$FENV_VERSION/bin/$tool
  printf '#!/bin/sh\necho managed-%s\n' "$tool" > "$managed"
  printf '#!/bin/sh\necho system-%s\n' "$tool" > "$tools/$tool"
  chmod +x "$managed" "$tools/$tool"
done

install_keg() {
  local keg=$brew/Cellar/fenv/$1
  mkdir -p "$keg/bin" "$keg/libexec"
  cp -R "$repo"/{bin,completions,libexec,share,shims} "$keg/libexec/"
  printf '%s\n' "$1" > "$keg/libexec/libexec/fenv-version"
  printf '#!/bin/bash\nexec %q "$@"\n' "$keg/libexec/bin/fenv" > "$keg/bin/fenv"
  chmod +x "$keg/bin/fenv"
}

export repo
for shell in bash zsh; do
  command -v "$shell" >/dev/null || continue
  export shell
  "$shell" -s <<'CHECK'
set -eu
tail=":$tools::/usr/bin:$tools:/bin:/unrelated/shims:/has * [spaces]:"
export PATH="$repo/bin:$tail$repo/shims:$repo/bin:$repo/shims:"
init=$(fenv init "$shell")
PATH="$tools:$PATH"
[[ $(flutter) == system-flutter ]]
eval "$init"
[[ $PATH == "$repo/shims:$repo/bin:$tools:$tail" ]]
eval "$(fenv init "$shell")"
[[ $PATH == "$repo/shims:$repo/bin:$tools:$tail" ]]
[[ $(flutter) == managed-flutter && $(dart) == managed-dart ]]
[[ $(fenv root) == "$FENV_ROOT" ]]
ln -s "$repo/shims" "$HOME/shim-alias-$shell"
PATH="$repo/shims:$repo/bin:$HOME/shim-alias-$shell:$tools:$tail"
fenv shell system
[[ $(fenv which flutter) == "$tools/flutter" && $(dart) == system-dart ]]
fenv shell --unset
unset PATH
eval "$init"
[[ $PATH == "$repo/shims:$repo/bin" ]]
echo "$shell: precedence, eval-time PATH preservation and system passed"
CHECK

  for scenario in retained removed no-opt; do
    export scenario brew="$temp/brew * [$shell] $scenario"
    mkdir -p "$brew/bin" "$brew/opt"
    install_keg 0.2.0_1
    install_keg 0.3.0
    "$shell" -s <<'CHECK'
set -eu
cellar=$brew/Cellar/fenv
old=$cellar/0.2.0_1
new=$cellar/0.3.0
alias_dir=$brew/opt/fenv/libexec
ln -s "$old/bin/fenv" "$brew/bin/fenv"
if [[ $scenario != no-opt ]]; then ln -s "$old" "$brew/opt/fenv"; fi
other="$cellar/dev/libexec/shims:$old/libexec/bin-extra:$old/extra/libexec/bin:/other/Cellar/fenv/0.2.0/libexec/shims"
tail="$brew/bin:$tools:/usr/bin:/bin:$other"
export PATH=$tail
eval "$(fenv init "$shell")"
[[ $(fenv --version) == "fenv 0.2.0_1" && $(flutter) == managed-flutter ]]
ln -sfn "$new/bin/fenv" "$brew/bin/fenv"
if [[ $scenario != no-opt ]]; then ln -sfn "$new" "$brew/opt/fenv"; fi
if [[ $scenario == removed ]]; then mv "$old" "$brew/removed"; fi
if [[ $scenario != no-opt ]]; then
  [[ $PATH == "$alias_dir/shims:$alias_dir/bin:$tail" ]]
  [[ $(fenv --version) == "fenv 0.3.0" && $(flutter) == managed-flutter ]]
else
  alias_dir=$new/libexec
  # A stale opt alias is not proof that the current executable belongs to it.
  ln -s "$old" "$brew/opt/fenv"
fi
# Migrate an already-running shell whose old init pinned physical paths.
PATH="$old/libexec/shims:$old/libexec/bin:$tail"
if [[ $scenario == no-opt ]]; then
  PATH="$brew/opt/fenv/libexec/shims:$brew/opt/fenv/libexec/bin:$PATH"
fi
[[ $(FENV_VERSION=system "$brew/bin/fenv" which flutter) == "$tools/flutter" ]]
eval "$("$brew/bin/fenv" init "$shell")"
eval "$(fenv init "$shell")"
[[ $PATH == "$alias_dir/shims:$alias_dir/bin:$tail" ]]
[[ $(fenv --version) == "fenv 0.3.0" && $(dart) == managed-dart ]]
[[ $(FENV_VERSION=system flutter) == system-flutter ]]
echo "$shell: Homebrew $scenario passed"
CHECK
  done
done
