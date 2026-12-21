# fenv

[English](README.md)

fenv 是面向 macOS 和 Linux 的 Flutter SDK 版本管理工具，支持 Flutter 官方版和 [CPF-Flutter 鸿蒙版](https://gitcode.com/CPF-Flutter/flutter_flutter)。

fenv 的设计灵感来自 [pyenv](https://github.com/pyenv/pyenv)、[rbenv](https://github.com/rbenv/rbenv) 和 [nodenv](https://github.com/nodenv/nodenv)。你可以为不同项目锁定不同的 SDK 版本，日常仍然直接使用 `flutter` 和 `dart`。

## 安装

通过 [Homebrew Tap](https://github.com/gavinliu/homebrew-tap) 安装 fenv。

```sh
brew install gavinliu/tap/fenv
```

SDK 和配置默认存放在 `~/.fenv`。如需更改，请将 `FENV_ROOT` 设为绝对路径。

### 配置 Shell

将对应的初始化命令添加到 Shell 配置中，放在其他工具设置 `PATH` 的命令之后。

**zsh**

```zsh
eval "$(fenv init zsh)"
```

**Bash**

```bash
eval "$(fenv init bash)"
```

打开新终端，运行 `fenv --version` 查看已安装的版本。

### 更新 fenv

```sh
brew update
brew upgrade gavinliu/tap/fenv
```

## 使用

### 安装 SDK 并锁定项目版本

```sh
fenv install 3.29.3
cd /path/to/flutter-project
fenv local 3.29.3
flutter --version
dart --version
```

`fenv local` 会将版本号写入 `.flutter-version`。把这个文件提交到 Git，团队成员就能在项目目录运行 `fenv install` 安装相同版本的 SDK。

### 查看版本列表与安装最新稳定版

```sh
fenv install --list
fenv install --list-all
fenv install latest
```

`--list` 列出稳定版，`--list-all` 还会列出预发布版。

`latest` 默认选择本地版本目录中的 Flutter 官方最新稳定版。加上 `--source ohos` 可选择鸿蒙版。`fenv local latest` 和 `fenv global latest` 都会保存具体版本号。

### 使用鸿蒙 Flutter

```sh
fenv install --list --source ohos
fenv install 3.41.10-ohos-1.0.1
fenv local 3.41.10-ohos-1.0.1
flutter --version
```

官方 SDK 和鸿蒙 SDK 可以同时安装。把完整的鸿蒙标签写入 `.flutter-version` 即可选中对应 SDK。构建 HAP 时，按 [CPF-Flutter 项目文档](https://gitcode.com/CPF-Flutter/flutter_flutter) 配置鸿蒙工具链。

## 工作原理

Shell 初始化后，`$(fenv root)/shims` 位于 `PATH` 最前面。每次运行 `flutter` 或 `dart` 时，fenv 按以下顺序选择 SDK。

1. 当前终端的 `FENV_VERSION`，可用 `fenv shell` 设置。
2. 当前目录或父目录中最近的 `.flutter-version`。
3. 通过 `fenv global` 设置的用户默认版本。
4. `system`，即使用原有 `PATH` 中的命令。

`fenv install` 通过 `flutter-build` 下载并初始化 SDK，安装到 `$(fenv root)/versions`。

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

## 常见问题

| 问题 | 处理方法 |
| --- | --- |
| Flutter 版本不对 | 运行 `fenv version` 查看当前版本及配置来源。 |
| Shell 没有使用 fenv | 检查 Shell 初始化配置，用 `command -v flutter` 确认是否指向 shim。 |
| IDE 需要 SDK 路径 | 在项目目录运行 `fenv prefix`。 |
| SDK 安装不完整 | 备份本地改动，移走不完整的 SDK，再运行 `fenv install <版本号>`。 |

路径检查、安装中断恢复和卸载残留清理详见[故障排查指南](docs/troubleshooting.zh.md)。

## 开发

安装 Bash、zsh 和 Git 后，运行 `bash tests/regressions.sh`。测试方法和版本目录更新步骤详见[开发指南](docs/development.zh.md)。

<details>
<summary>在构建脚本中检查初始化结果</summary>

交互式 Shell 的单行写法可能掩盖 `fenv init` 的失败。构建脚本请选用下方对应的命令，并在行末加上 `|| exit $?`，让构建在初始化失败时停止。

```zsh
fenv_init_script="$(fenv init zsh)" && eval "$fenv_init_script" && unset fenv_init_script
```

```bash
fenv_init_script="$(fenv init bash)" && eval "$fenv_init_script" && unset fenv_init_script
```

</details>
