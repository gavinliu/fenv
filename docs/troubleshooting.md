# Troubleshooting fenv

[README](../README.md) · [简体中文](troubleshooting.zh.md)

## Flutter or Dart uses the wrong SDK

Run these commands from the affected project.

```sh
fenv version
command -v flutter
command -v dart
fenv which flutter
fenv which dart
```

| Check | Expected result | If it differs |
| --- | --- | --- |
| `fenv version` | The version and the setting that selected it | Use `fenv shell --unset` to clear an unwanted shell override. Check the nearest `.flutter-version` and the default set by `fenv global`. |
| `command -v` | Both commands point into `$(fenv root)/shims` | Place [shell setup](../README.md#set-up-your-shell) after other changes to `PATH` and open a new terminal. |
| `fenv which` | For a managed SDK, both paths start with `$(fenv root)/versions/<version>/bin/` | Run `fenv versions` to check installed SDKs. If the selected version is missing, run `fenv install`. |

If the list of installed SDKs changes when you switch directories, check `fenv root`. Set `FENV_ROOT` to an absolute path before initializing your shell. The default is `"$HOME/.fenv"`.

## Invalid version file

fenv searches parent directories only when the nearer `.flutter-version` is absent. A directory, a broken symlink or an unreadable file stops the search. A symlink to a readable version file works.

Check the path in the error. A version file should contain a single plain-text version. To replace a corrupt file, run `fenv local <version>` in the directory that contains it, or `fenv global <version>` for the user default. Inspect a directory or symlink before replacing it.

A NUL byte stops version selection. Normal uninstall also checks the project and global files for usage warnings, even with `--force` or a shell override. A NUL in either file stops uninstall. `fenv uninstall --cleanup` skips these checks.

With an invalid selection, `fenv versions` still lists installed SDKs on standard output, warns on standard error and omits the active marker. A successful listing returns 0. Commands that need a valid selection, including `fenv version`, `fenv which` and `fenv exec`, fail until you fix the configuration.

## The IDE cannot find the SDK

Run `fenv prefix` in the project and give the IDE the resulting SDK directory. The path from `fenv which flutter` points to the executable.

For `system`, `fenv prefix system` follows symlinks without running Flutter. It looks for an executable `bin/flutter` and `packages/flutter/pubspec.yaml`. It does not check the origin or require `bin/dart`. If a wrapper hides the SDK, put the SDK's own `bin` directory on `PATH`. With `system` selected, `fenv which flutter` and `fenv exec flutter` still use the command on `PATH`.

## A release is missing or has no Dart launcher

`fenv install --list-all` reads the catalog bundled with fenv, including prereleases. If a new tag is missing, [update fenv](../README.md#update-fenv) and check again.

Some older releases, including Flutter 1.17.5, lack `bin/dart`. The terminal marks known cases as `[not installable: no bin/dart]`. fenv omits those versions from install completion and rejects them before cloning. Choose a release with both launchers, such as 1.20.0. If the older SDK is already on `PATH`, you can run its Flutter command directly through fenv.

```sh
FENV_VERSION=system fenv exec flutter --version
```

## Installation reports an incomplete SDK or refuses to reuse it

1. Check the directory named in the error, usually `$(fenv root)/versions/<version>`. Both `bin/flutter` and `bin/dart` must point to nonempty executable files.
2. If fenv reports a Git commit mismatch or cannot verify the source, check whether you upgraded the checkout manually or used a mirror. fenv leaves the existing SDK in place. See the [installation checks](development.md#sdk-installation-checks).
3. If you want a fresh installation, first save any local changes and make sure no job is using the SDK. Move only the affected SDK aside and run `fenv install <version>` again.

## An install or uninstall is waiting for a lock

Both operations share a lock for each SDK version. Wait for an active job to finish. If the error mentions permissions, check write access to the reported directory.

### Recover after a forced stop

A power loss or `SIGKILL` can leave a lock and, during installation, a staging directory. fenv does not remove these automatically.

1. Pause new jobs for this version. Check the original job, its Git and Flutter children, and any queued installs or uninstalls on every host sharing the directory. A PID may be hidden or reused. **If you cannot confirm that all jobs have stopped, leave the lock in place.**
2. Recheck the lock reported in the error. Move **only the confirmed abandoned lock directory** to a new backup location. Leave the installed SDK in place and retry the interrupted operation.
3. Old staging directories do not block a retry. To identify one, match its version, PID and full path against the original `Staging Flutter` message on standard error. Keep it if the log is missing or ownership is unclear. Never delete `.install.*` by pattern.

## Uninstall cleanup is pending

Fix the reported permission or I/O error, then run `fenv uninstall --cleanup <version>`. In a noninteractive script, use `fenv uninstall --cleanup --force <version>`.

You can reinstall before cleanup. Cleanup removes only the files detached by the previous uninstall and leaves the new SDK in place. Finish cleanup before another normal uninstall. If fenv reports an unrecognized directory, inspect it separately. Never delete hidden directories by pattern.
