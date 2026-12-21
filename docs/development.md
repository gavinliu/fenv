# Developing fenv

[README](../README.md) · [Troubleshooting](troubleshooting.md) · [简体中文](development.zh.md)

## Run the tests

From the repository root, run the suite with Bash, zsh and Git installed.

```sh
bash tests/regressions.sh
```

The [suite runner](../tests/regressions.sh) runs the smoke test and focused regressions with local Git repositories. It works offline. On macOS it uses the system Bash and awk. The [installation workflow](../.github/workflows/install.yml) also runs separate checks on Linux and macOS for real Flutter and CPF-Flutter installations and the public Homebrew tap.

## Shell initialization in scripts

`fenv init` creates or updates the `flutter` and `dart` shims in `$(fenv root)/shims`. It prints shell code that puts this directory first on `PATH` when evaluated.

If initialization fails, evaluating empty output can still return success. In a build script, check the exit status before evaluating the output so the build stops before it can use another SDK.

```bash
fenv_init_script="$(fenv init bash)" || exit $?
eval "$fenv_init_script" || exit $?
unset fenv_init_script
```

For zsh, use `fenv init zsh`. Keep `exit` out of interactive shell configuration.

[The initialization test](../tests/init-status.sh) verifies in Bash and zsh that the script preserves the failure status, skips partial output and leaves `PATH` unchanged. It also checks that initialization succeeds after the problem is fixed.

## SDK installation checks

[flutter-build](../bin/flutter-build) locks the destination, clones the catalog tag into a staging directory and verifies the commit. It runs Flutter to download the host binaries, checks both launchers again, then moves the initialized SDK into `$(fenv root)/versions`.

- **Fresh install and reuse.** Both `bin/flutter` and `bin/dart` must resolve to nonempty, executable regular files. The `bin` directory cannot be a symlink. Launcher symlinks must be relative, match the Git checkout and stay inside the SDK at every step.
- **Existing SDK.** [Reuse checks](../libexec/fenv-sdk-identity) compare the checkout's HEAD and recorded Git remote URL with the catalog. A commit mismatch and an unverifiable source produce distinct errors. Neither replaces the SDK. These checks do not detect every uncommitted change.
- **Running commands.** fenv checks that both managed launchers point to nonempty executable files. It skips Git verification, so manually unpacked SDKs, symlinks and mirror checkouts can work even when `fenv install` refuses to reuse them. For `system`, fenv checks only the requested launcher. An empty file at the selected path stops execution without trying a later match on `PATH`.

## Maintain the version catalog

[versions.tsv](../share/flutter-build/versions.tsv) has three tab-separated fields per row. The tag must be unique across sources. The repository URL must use HTTPS or a local `file:///` path. The last field is the Git commit SHA in 40 lowercase hexadecimal characters.

To try a custom catalog, set `FLUTTER_BUILD_DEFINITIONS` to the directory containing your `versions.tsv`. The following commands read the local catalog without downloading SDKs.

```sh
bin/fenv install --list --source flutter
bin/fenv install --list-all --source ohos
bin/fenv latest --source ohos
```

Lists are sorted by version. When piped or redirected, each row contains the version and source separated by a tab. The list includes known releases without `bin/dart`, but only terminal output shows the warning.

### Refresh the bundled catalog

The [update workflow](../.github/workflows/update-versions.yml) runs [tools/update-definitions](../tools/update-definitions) with tags from both repositories. To reproduce the refresh locally, run the following from the repository root with network access.

```sh
(
  set -e
  tags=$(mktemp -d)
  trap 'rm -rf -- "$tags"' EXIT
  git ls-remote --tags https://github.com/flutter/flutter.git > "$tags/flutter.txt"
  git ls-remote --tags https://gitcode.com/CPF-Flutter/flutter_flutter.git > "$tags/ohos.txt"
  tools/update-definitions "$tags/flutter.txt" "$tags/ohos.txt"
  git diff -- share/flutter-build/versions.tsv
)
```

The refresh only adds tags. If an existing tag disappears, changes repository or commit, or becomes ambiguous, the tool reports the conflict and preserves the previous catalog. Check both tag lists and the upstream records before retrying.

### Verify older releases

[no-dart.tsv](../share/flutter-build/no-dart.tsv) identifies verified releases without `bin/dart`. Inspect the exact commit in a checkout of the SDK repository with `git ls-tree <commit> -- bin/flutter bin/dart`. Only add a row after confirming that `bin/dart` is absent. Copy the complete tag, URL and commit from `versions.tsv` so a different SDK with the same tag remains unaffected.
