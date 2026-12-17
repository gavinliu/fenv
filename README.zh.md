# fenv

[English](README.md)

fenv 是面向 macOS 和 Linux 的 Flutter SDK 版本管理工具。项目可以各自锁定版本，日常仍然直接运行 `flutter` 和 `dart`。支持 Flutter 官方版和 [CPF-Flutter 鸿蒙版](https://gitcode.com/CPF-Flutter/flutter_flutter)。

fenv 沿用 [pyenv](https://github.com/pyenv/pyenv)、[rbenv](https://github.com/rbenv/rbenv) 和 [nodenv](https://github.com/nodenv/nodenv) 的设计思路。多个版本并排安装，项目用版本文件锁定具体版本，`PATH` 上的轻量 shim 在命令执行时按当前目录选中 SDK。没有版本文件的项目可以使用用户默认版本，当前终端也可以临时覆盖。安装负责准备 SDK，版本选择负责决定这次命令用哪套 SDK。

## 安装

通过 [Homebrew Tap](https://github.com/gavinliu/homebrew-tap) 安装 fenv：

```sh
brew install gavinliu/tap/fenv
```

SDK 和用户配置默认存放在 `~/.fenv`。如果自定义 `FENV_ROOT`，请用 `"$HOME/.fenv"` 这样的绝对路径，避免切换目录后读到另一份缓存。

### 配置 Shell

将初始化命令加到 Shell 配置中，放在其他工具设置 `PATH` **之后**。重复执行会把 fenv 的 shim 重新放在最前面。

**zsh**

```zsh
fenv_init_script="$(fenv init zsh)" && eval "$fenv_init_script" && unset fenv_init_script
```

**Bash**

```bash
fenv_init_script="$(fenv init bash)" && eval "$fenv_init_script" && unset fenv_init_script
```

先保存输出，初始化成功后再执行。否则，fenv 无法创建 shim 时，直接执行空输出也会显示成功。初始化失败时，上面的写法会返回错误并保留原来的 `PATH`。构建脚本中，请在整条命令末尾加上 `|| exit $?`，避免失败后继续使用其他 SDK。交互式 Shell 配置中不要加 `exit`。

打开新终端。`fenv --version` 只能确认管理器的版本。锁定 SDK 后，还要按下方示例核对两个命令的实际路径。

### 更新 fenv

先刷新 Homebrew Tap，再升级 fenv。

```sh
brew update
brew upgrade gavinliu/tap/fenv
```

旧终端可能还指向 Homebrew 的旧版本目录。请打开新终端，或通过新版入口重新初始化一次（Bash 用户将 `zsh` 换成 `bash`）：

```sh
fenv_brew_prefix="$(brew --prefix)" &&
  fenv_init_script="$("$fenv_brew_prefix/bin/fenv" init zsh)" &&
  eval "$fenv_init_script" && unset fenv_init_script fenv_brew_prefix
```

如果 Homebrew 的 `opt/fenv` 链接指向这份安装，初始化就会使用这个稳定路径，后续可自动跟随升级。否则，升级后需要重新初始化。

## 使用

### 安装 SDK 并锁定项目版本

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

两次 `command -v` 的结果都应指向 `$(fenv root)/shims`（默认为 `~/.fenv/shims`）。两次 `fenv which` 的结果都应在 `$(fenv root)/versions/3.29.3/bin` 下。如果 SDK 版本不对，运行 `fenv version` 查看是否被当前终端的设置覆盖。

把 `.flutter-version` 提交到 Git，团队成员就能共享同一个具体版本。之后在项目目录直接运行 `fenv install`，即可安装选中的版本。

### 查看版本列表与选择最新稳定版

```sh
fenv install --list
fenv install --list-all
fenv install --list --source flutter
fenv install --list-all --source ohos
fenv install latest
fenv install latest --source ohos
```

列表离线读取随工具分发的版本目录。`--list` 显示稳定版，`--list-all` 同时显示预发布版。列表按版本号排序，第二列显示来源。接管道或重定向时，两列用 Tab 分隔。

目录记录的是 Git 标签，不保证每个版本都能安装。例如 Flutter 1.17.5 没有 `bin/dart`。终端列表会标出这些旧版，`fenv install` 不再补全它们，手动指定时会在克隆前说明原因。接管道时仍保留全部记录和原来的两列格式。如果旧 SDK 已在 `PATH` 上，可用 `FENV_VERSION=system fenv exec flutter --version`。目录中的 1.20.0 已有两个启动脚本。

`latest` 默认选择本地目录中的 Flutter 官方最新稳定版，使用 `--source ohos` 可切换到 CPF-Flutter。`fenv local latest` 和 `fenv global latest` 接受相同的来源参数，并写入解析出的具体版本号。

### 使用鸿蒙 Flutter

```sh
fenv install --list --source ohos
fenv install 3.41.10-ohos-1.0.1
fenv local 3.41.10-ohos-1.0.1
flutter --version
```

官方 SDK 和鸿蒙 SDK 可以同时安装。把完整的鸿蒙标签写入 `.flutter-version` 即可选中对应 SDK。构建 HAP 时，按 [CPF-Flutter 项目文档](https://gitcode.com/CPF-Flutter/flutter_flutter) 配置鸿蒙工具链。

## 工作原理

`fenv init` 在 `$(fenv root)/shims` 下创建或更新 `flutter` 和 `dart`，并输出 Shell 代码。执行这段代码后，shim 目录才会排到 `PATH` 首位。每次运行 `flutter` 或 `dart`，shim 都会解析当前版本并执行对应 SDK 中的命令。版本按以下优先级选择：

1. `FENV_VERSION` 环境变量，可用 `fenv shell` 设置。
2. 从当前目录向上找到的最近一份 `.flutter-version`。
3. 由 `fenv global` 设置的用户默认版本。
4. `system`，即使用常规 `PATH` 中找到的命令。

只有版本文件不存在时，才会继续查找下一级配置。遇到目录、失效的符号链接或不可读的文件，fenv 会停止选择并提示路径。指向可读版本文件的符号链接可以正常使用。

版本文件应为纯文本。遇到 NUL（空字节）时，fenv 会停止选版，不会把前后两段拼成另一个版本号。普通卸载即使用了 `--force` 或设置了终端覆盖，也会检查最近的项目版本文件和全局版本文件，以便提醒你哪些配置仍在使用该 SDK。任一文件含 NUL 都会中止卸载。可在对应目录运行 `fenv local <版本>`，或用 `fenv global <版本>` 重写全局配置。`--cleanup` 只清理已卸载的残留，不读取这两份配置。

`fenv prefix system` 会沿软链接查找 SDK 的实际目录，不会执行 Flutter。它根据可执行的 `bin/flutter` 和 `packages/flutter/pubspec.yaml` 识别目录，不验证 SDK 来源，也不要求旧版 SDK 提供 `bin/dart`。如果无法从包装脚本或自定义布局中确定 SDK 目录，`prefix` 会报错，不会猜测 IDE 路径。选择 `system` 时，`fenv which flutter` 和 `fenv exec flutter` 仍按 `PATH` 查找命令。

`fenv install` 将安装交给 `flutter-build`。它克隆本地目录记录的 Git 标签，校验提交，再由 Flutter 下载适合主机的二进制产物。初始化成功后，SDK 才会移入 `$(fenv root)/versions`。

首次安装和重复安装时，Flutter 和 Dart 入口都必须是非空、可执行的普通文件，或是 Git 提交中自带的相对符号链接。链接的每一步都必须留在 SDK 内，最终指向非空、可执行的普通文件。`bin` 目录本身不能是链接。运行时，托管 SDK 的任一入口为空都会被拒绝。`system` 只检查要运行的那个入口；如果它是空文件，fenv 会报错，不会改用 `PATH` 中靠后的同名命令。

只有 `fenv install` 会核对已有 SDK 与版本表是否一致。提交不匹配和来源无法核实会分别提示，安装不会覆盖已有的 SDK。这不是对所有未提交改动的检查。只要 Flutter 和 Dart 都能运行，手动解压的 SDK、符号链接或镜像仓库仍可正常选择和使用。

### 常见问题

- **缺少 Flutter 或 Dart**：检查 `$(fenv root)/versions/<版本号>/bin` 中的两个可执行文件。如果 SDK 不完整，先检查并保留本地改动，再移走原目录，运行 `fenv install <版本号>`。
- **版本配置无效**：`fenv versions` 会在标准错误中指出配置来源，在标准输出中列出已安装的 SDK，不标记当前版本。只要列表读取成功，退出码就是 0。`fenv version`、`fenv which` 和 `fenv exec` 仍会失败，请先修正对应的文件或环境变量。
- **卸载后仍有残留**：先解决提示路径的权限或读写问题，再运行 `fenv uninstall --cleanup <版本>`（脚本中加 `--force`）。此时仍可重装；清理命令只删除上次卸载的残留，不会删除新装的 SDK。再次正常卸载前需先清理残留。不要批量删除其他隐藏目录。
- **安装锁**：有进程正在安装或卸载时请等待。若提示权限不足，请检查对应目录的写权限。

#### 强制中断后如何恢复

`SIGKILL` 或断电可能留下版本锁。若中断时正在安装，还可能留下临时目录。fenv 不会自动清理这些残留。

1. 暂停使用同一 SDK 的新任务。检查原任务、Git 和 Flutter 子进程，以及排队中的安装或卸载任务。若多台机器共享目录，需逐台确认。PID 可能不可见或已被复用，不能单凭它判断锁已失效。无法确认时不要动锁。
2. 确认相关任务全部停止后，重新核对锁。**只把报错中已确认失效的锁目录**移到新的备份位置，然后重试 `fenv install <版本号>`。不要移动已安装的 SDK。
3. 旧临时目录不影响重试。需要辨认时，核对原安装日志中 `Staging Flutter` 一行的版本号、PID 和完整路径（输出到标准错误）。没有日志或归属不明时请保留，不要批量删除 `.install.*`。

## 命令参考

| 命令 | 用途 |
| --- | --- |
| `fenv install [version]` | 安装指定版本、`latest`，或在省略参数时安装当前选中的版本。 |
| `fenv uninstall [--force] <version>` | 卸载由 fenv 管理的 SDK。脚本可用 `--force` 跳过确认。 |
| `fenv local [version]` | 查看或设置项目版本。用 `--unset` 清除。 |
| `fenv global [version]` | 查看或设置用户默认版本。用 `--unset` 清除。 |
| `fenv shell [version]` | 查看或设置当前终端的版本覆盖。用 `--unset` 清除。 |
| `fenv version` / `fenv versions` | 查看当前版本与配置来源，或列出已安装 SDK。 |
| `fenv latest [--source flutter\|ohos]` | 输出本地目录中的最新稳定版。 |
| `fenv which <flutter\|dart>` | 显示实际运行的可执行文件路径。 |
| `fenv root` / `fenv prefix [version]` | 显示 fenv 数据目录或 SDK 目录。可用 `prefix` 获取 IDE 所需的 SDK 路径。 |
| `fenv exec <command> [...]` | 将选中的 SDK 加入 `PATH` 后执行命令，可用于 CI。 |
| `fenv init <bash\|zsh>` / `fenv completions <bash\|zsh>` | 输出 Shell 初始化或补全代码。 |
| `fenv --version` / `fenv help` | 查看 fenv 自身版本或命令帮助。 |

## 开发

安装 Bash、zsh 和 Git 后运行 `bash tests/regressions.sh`。它会用本地 Git 仓库运行 `tests/smoke.sh` 和专项回归测试。[安装验证工作流](.github/workflows/install.yml) 在 PR 中分别用 Linux 和 macOS 运行这组测试，另外保留 Homebrew 和真实 SDK 的安装验证。

版本定义存放于 `share/flutter-build/versions.tsv`。更新定义时，从两个仓库获取 Git 标签后执行：

```sh
git ls-remote --tags https://github.com/flutter/flutter.git > /tmp/flutter-tags.txt
git ls-remote --tags https://gitcode.com/CPF-Flutter/flutter_flutter.git > /tmp/flutter-ohos-tags.txt
tools/update-definitions /tmp/flutter-tags.txt /tmp/flutter-ohos-tags.txt
```

每行用 Tab 分隔，依次是唯一标签、HTTPS 或本地 `file:///` 仓库地址、40 位小写 Git 提交 SHA。用 `FLUTTER_BUILD_DEFINITIONS` 可以指定存放自定义 `versions.tsv` 的目录。自动更新只新增标签。遇到标签缺失、来源或提交变更、标签重名时，工具会停止更新，保留原表供人工核对。

`share/flutter-build/no-dart.tsv` 只记录已核实缺少 `bin/dart` 的官方条目，按标签、仓库地址和提交精确匹配。新增前请用 `git ls-tree <commit> -- bin/flutter bin/dart` 核对，不要按版本号推断。
