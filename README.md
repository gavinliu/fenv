# fenv

[简体中文](README.zh.md)

fenv manages Flutter SDKs on macOS and Linux. It supports both upstream Flutter and [CPF-Flutter for OpenHarmony](https://gitcode.com/CPF-Flutter/flutter_flutter).

Inspired by [pyenv](https://github.com/pyenv/pyenv), [rbenv](https://github.com/rbenv/rbenv), and [nodenv](https://github.com/nodenv/nodenv), fenv lets you pin a different SDK for each project and keep using `flutter` and `dart` as usual.

## Installation

Install fenv from the [Homebrew tap](https://github.com/gavinliu/homebrew-tap).

```sh
brew install gavinliu/tap/fenv
```

SDKs and settings live in `~/.fenv` by default. To change it, set `FENV_ROOT` to an absolute path.

### Set up your shell

Add the command for your shell to its configuration after other tools set `PATH`.

**zsh**

```zsh
eval "$(fenv init zsh)"
```

**Bash**

```bash
eval "$(fenv init bash)"
```

Open a new terminal and run `fenv --version` to check the installed version.

### Update fenv

```sh
brew update
brew upgrade gavinliu/tap/fenv
```

## Usage

### Install an SDK and pin a project

```sh
fenv install 3.29.3
cd /path/to/flutter-project
fenv local 3.29.3
flutter --version
dart --version
```

`fenv local` writes the version to `.flutter-version`. Commit this file so teammates can run `fenv install` in the project to install the same SDK.

### List releases and install the latest stable version

```sh
fenv install --list
fenv install --list-all
fenv install latest
```

`--list` shows stable releases. `--list-all` includes prereleases.

`latest` selects the newest stable upstream Flutter release in the bundled catalog. Add `--source ohos` for CPF-Flutter. Both `fenv local latest` and `fenv global latest` save the exact version number.

### Use Flutter for OpenHarmony

```sh
fenv install --list --source ohos
fenv install 3.41.10-ohos-1.0.1
fenv local 3.41.10-ohos-1.0.1
flutter --version
```

Upstream and OpenHarmony SDKs can coexist. Use the full tag in `.flutter-version` to select the OpenHarmony SDK. To build HAP packages, follow the OpenHarmony tooling setup in the [CPF-Flutter documentation](https://gitcode.com/CPF-Flutter/flutter_flutter).

## How it works

Shell setup puts `$(fenv root)/shims` first on `PATH`. Each time you run `flutter` or `dart`, fenv checks these settings in order.

1. The current shell override (`FENV_VERSION`, set by `fenv shell`).
2. The nearest `.flutter-version` in the current directory or its parents.
3. The user default set by `fenv global`.
4. `system`, which uses the existing command on `PATH`.

`fenv install` uses `flutter-build` to download and initialize SDKs under `$(fenv root)/versions`.

## Command reference

| Command | Purpose |
| --- | --- |
| `fenv install [version]` | Install an explicit version, `latest`, or the selected version when omitted. |
| `fenv uninstall [--force] <version>` | Remove a managed SDK. Use `--force` to skip confirmation in scripts. |
| `fenv local [version]` | Read or set the project version. Use `--unset` to clear it. |
| `fenv global [version]` | Read or set the user default. Use `--unset` to clear it. |
| `fenv shell [version]` | Read or set the current shell override. Use `--unset` to clear it. |
| `fenv version` / `fenv versions` | Show the active version and how it was selected, or list installed SDKs. |
| `fenv latest [--source flutter\|ohos]` | Print the latest stable version in the local catalog. |
| `fenv which <flutter\|dart>` | Print the executable that will run. |
| `fenv root` / `fenv prefix [version]` | Print the fenv data directory or the SDK directory. Use `prefix` to locate an SDK for an IDE. |
| `fenv exec <command> [...]` | Run a command with the selected SDK on `PATH`, including in CI. |
| `fenv init <bash\|zsh>` / `fenv completions <bash\|zsh>` | Print shell initialization or completion code. |
| `fenv --version` / `fenv help` | Show the fenv version or CLI help. |

## Troubleshooting

| Problem | What to do |
| --- | --- |
| Wrong Flutter version | Run `fenv version` to see which setting selected it. |
| Shell bypasses fenv | Check shell setup and run `command -v flutter` to locate the shim. |
| IDE needs the SDK path | Run `fenv prefix` in the project. |
| Incomplete SDK | Back up local changes, move the incomplete SDK aside, then run `fenv install <version>`. |

See the [troubleshooting guide](docs/troubleshooting.md) for path checks, interrupted installs and uninstall cleanup.

## Development

Run `bash tests/regressions.sh` with Bash, zsh and Git installed. See the [development guide](docs/development.md) for testing and catalog updates.

<details>
<summary>Checking initialization in build scripts</summary>

The interactive one-liner can hide a failed `fenv init`. In a build script, use the command for your shell below and append `|| exit $?` to stop the build on failure.

```zsh
fenv_init_script="$(fenv init zsh)" && eval "$fenv_init_script" && unset fenv_init_script
```

```bash
fenv_init_script="$(fenv init bash)" && eval "$fenv_init_script" && unset fenv_init_script
```

</details>
