# fenv

[简体中文](README.zh.md)

fenv manages multiple Flutter SDK versions on macOS and Linux. Pin a version per project and run `flutter` and `dart` as usual. fenv supports both upstream Flutter and the [CPF-Flutter OpenHarmony fork](https://gitcode.com/CPF-Flutter/flutter_flutter).

fenv follows the design of [pyenv](https://github.com/pyenv/pyenv), [rbenv](https://github.com/rbenv/rbenv), and [nodenv](https://github.com/nodenv/nodenv). Keep several SDK versions installed side by side, record the exact version in a project file, and let lightweight shims on `PATH` select it when a command runs. A user default covers projects without a version file, and a shell override lets you try another version for one session. Installation supplies the SDKs that version selection can use.

## Installation

Install fenv from the [Homebrew tap](https://github.com/gavinliu/homebrew-tap):

```sh
brew install gavinliu/tap/fenv
```

fenv stores SDKs and user settings in `~/.fenv` by default. If you set `FENV_ROOT`, use an absolute path such as `"$HOME/.fenv"` so changing directories won't switch caches.

### Set up your shell

Add the initialization command to your shell configuration **after** other tools set `PATH`. Repeating it puts fenv's shims back in front.

**zsh**

```zsh
fenv_init_script="$(fenv init zsh)" && eval "$fenv_init_script" && unset fenv_init_script
```

**Bash**

```bash
fenv_init_script="$(fenv init bash)" && eval "$fenv_init_script" && unset fenv_init_script
```

Capture the output first: if fenv cannot create its shims, evaluating empty output directly would report success. The commands above leave the existing `PATH` alone on that failure. In a build script, append `|| exit $?` to the whole command to stop before using a different SDK. Do not put `exit` in your interactive shell configuration.

Open a new terminal. `fenv --version` checks the manager only. After pinning an SDK, check both commands as shown below.

### Update fenv

Refresh the Homebrew tap, then upgrade fenv.

```sh
brew update
brew upgrade gavinliu/tap/fenv
```

A terminal opened before the upgrade may still use the previous Homebrew version directory. Open a fresh terminal or run the new entry point once (replace `zsh` with `bash` for Bash):

```sh
fenv_brew_prefix="$(brew --prefix)" &&
  fenv_init_script="$("$fenv_brew_prefix/bin/fenv" init zsh)" &&
  eval "$fenv_init_script" && unset fenv_init_script fenv_brew_prefix
```

When Homebrew's `opt/fenv` link points to this installation, initialization uses that stable path for future upgrades. Otherwise, repeat the step after upgrading.

## Usage

### Install an SDK and pin a project

```sh
fenv install 3.29.3
cd /path/to/flutter-project
fenv local 3.29.3
command -v flutter
command -v dart
fenv which flutter
fenv which dart
flutter --version
dart --version
```

Both `command -v` results should be in `$(fenv root)/shims` (default `~/.fenv/shims`). Both `fenv which` results should be under `$(fenv root)/versions/3.29.3/bin`. If the SDK differs, run `fenv version` to check for a shell override.

Commit `.flutter-version` to share the exact SDK version with your team. With that file in place, running `fenv install` from the project installs the selected version.

### List releases and select the latest stable version

```sh
fenv install --list
fenv install --list-all
fenv install --list --source flutter
fenv install --list-all --source ohos
fenv install latest
fenv install latest --source ohos
```

The lists read the bundled catalog offline. `--list` shows stable releases and `--list-all` includes prereleases. The output is sorted by version and shows the source in the second column. Piped or redirected output uses tabs between the columns.

A catalog entry records a Git tag, not a guarantee that the SDK can be installed. Some early Flutter releases lack `bin/dart` (including 1.17.5). The terminal marks these releases, and `fenv install` skips them in completion and rejects them before cloning. Piped lists still include them in the same two-column format. For an older SDK already on `PATH`, use `FENV_VERSION=system fenv exec flutter --version`. The bundled 1.20.0 tag has both launchers.

`latest` resolves to the newest stable upstream Flutter version in the local catalog by default. Add `--source ohos` for CPF-Flutter. `fenv local latest` and `fenv global latest` accept the same source option and save the resolved version number.

### Use Flutter for OpenHarmony

```sh
fenv install --list --source ohos
fenv install 3.41.10-ohos-1.0.1
fenv local 3.41.10-ohos-1.0.1
flutter --version
```

Upstream and OpenHarmony SDKs can coexist. Use the full tag in `.flutter-version` to select the OpenHarmony SDK. To build HAP packages, follow the OpenHarmony tooling setup in the [CPF-Flutter documentation](https://gitcode.com/CPF-Flutter/flutter_flutter).

## How it works

`fenv init` creates or updates the `flutter` and `dart` shims in `$(fenv root)/shims` and prints shell code. Evaluating that code prepends the shim directory to `PATH`. Each invocation of `flutter` or `dart` resolves the active SDK and runs its executable. Version selection follows this order:

1. `FENV_VERSION`, which can be set with `fenv shell`.
2. The nearest `.flutter-version` found in the current directory or its parents.
3. The user default set by `fenv global`.
4. `system`, which uses the existing command on `PATH`.

Only a missing version file allows fallback. A directory, a broken link or an unreadable file stops selection and reports the path. Symlinks to readable version files are supported.

Version files are plain text. A NUL byte stops selection rather than joining the surrounding text into a different version. A normal uninstall (even with `--force`) also stops if the nearest project file or the global setting contains a NUL: it checks both for warnings even with a shell override. Rewrite the affected file with `fenv local <version>` in its directory or `fenv global <version>`. Pending `--cleanup` does not read these settings.

`fenv prefix system` follows symlinks without running Flutter. It recognizes an SDK by its executable `bin/flutter` and `packages/flutter/pubspec.yaml`, not by its origin. Older SDKs need not have `bin/dart`. If a wrapper or custom layout hides the SDK directory, `prefix` fails rather than guessing an IDE path. With `system` selected, `fenv which flutter` and `fenv exec flutter` still use the command on `PATH`.

`fenv install` delegates to `flutter-build`. It clones the tag recorded in the local catalog, verifies the expected commit, and lets Flutter download the binaries for the host. It moves the SDK into `$(fenv root)/versions` after initialization succeeds.

At installation and reuse, both launchers must be nonempty regular executable files or relative links shipped in the Git checkout that resolve to such files without leaving the SDK. The `bin` directory itself must not be a link. An empty launcher also prevents selecting a managed SDK for execution. For `system`, fenv checks only the requested launcher and does not skip an empty command to run a different one later on `PATH`.

Only `fenv install` checks whether an existing SDK matches the catalog. It reports a different Git commit separately from an unverifiable source and never replaces the existing SDK. This is not a general check for uncommitted edits. You can still select and run a manually unpacked SDK, a symlink or a mirror checkout if both launchers work.

### Troubleshooting

- **Missing Flutter or Dart:** Check both executables under `$(fenv root)/versions/<version>/bin`. If the SDK is incomplete, inspect its contents and preserve any local work before moving it aside and running `fenv install <version>`.
- **Invalid selection:** `fenv versions` warns on stderr and lists installed SDKs on stdout without marking an active version. It returns 0 if the listing succeeds. Fix the reported file or environment variable before using `fenv version`, `fenv which` or `fenv exec`: these commands still fail on an invalid selection.
- **Uninstall cleanup pending:** Fix the reported permission or I/O error, then run `fenv uninstall --cleanup <version>` (add `--force` in scripts). Reinstalling is allowed: cleanup only removes the detached SDK, not a new installation. A normal uninstall is refused until cleanup succeeds. Never delete other hidden directories by pattern.
- **Installation lock:** Wait for an active install or uninstall. For permission errors, check write access to the indicated directory.

#### After a forced stop

`SIGKILL` or a power loss can leave a version lock and, during installation, a temporary directory. fenv does not reclaim them automatically.

1. Pause new jobs using the same SDK. Check the original job, its Git and Flutter children, and any waiting installers or uninstallers on all hosts sharing the directory. A missing, hidden or reused PID does not prove the lock is abandoned. If unsure, leave it in place.
2. Once everything has stopped, recheck the lock. Move **only the confirmed abandoned lock directory** reported in the error to a fresh backup location and retry `fenv install <version>`. Do not move the installed SDK.
3. The old staging directory does not block a retry. To identify it, match the version, PID and exact path in the original `Staging Flutter` message on stderr. Preserve it if the log is missing or ownership is uncertain. Never remove `.install.*` by pattern.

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

## Development

Run `bash tests/regressions.sh` with Bash, zsh and Git installed. It runs `tests/smoke.sh` and the focused regression suites with local Git fixtures. The [installation workflow](.github/workflows/install.yml) runs them on pull requests on Linux and macOS, separately from the Homebrew and real SDK installation checks.

Version definitions live in `share/flutter-build/versions.tsv`. To regenerate them, fetch the upstream tags and run:

```sh
git ls-remote --tags https://github.com/flutter/flutter.git > /tmp/flutter-tags.txt
git ls-remote --tags https://gitcode.com/CPF-Flutter/flutter_flutter.git > /tmp/flutter-ohos-tags.txt
tools/update-definitions /tmp/flutter-tags.txt /tmp/flutter-ohos-tags.txt
```

Each tab-separated row contains a unique tag, an HTTPS or local `file:///` repository URL and a 40-character lowercase Git commit SHA. Set `FLUTTER_BUILD_DEFINITIONS` to use a directory containing a custom `versions.tsv`. Automatic refreshes only add tags: a missing tag, changed source or commit, or ambiguous tag stops the update for review and leaves the previous catalog intact.

`share/flutter-build/no-dart.tsv` contains only verified upstream rows without `bin/dart`. Match the tag, repository and commit exactly. Check `git ls-tree <commit> -- bin/flutter bin/dart` before adding a row; never infer compatibility from the version number.
