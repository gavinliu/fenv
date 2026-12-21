# fenv 开发指南

[返回 README](../README.zh.md) · [故障排查](troubleshooting.zh.md) · [English](development.md)

## 运行测试

安装 Bash、zsh 和 Git 后，在仓库根目录运行以下命令。

```sh
bash tests/regressions.sh
```

[测试脚本](../tests/regressions.sh) 使用本地 Git 仓库运行冒烟测试和专项回归测试，可离线执行。在 macOS 上，脚本使用系统自带的 Bash 和 awk。[安装验证工作流](../.github/workflows/install.yml) 还会在 Linux 和 macOS 上分别验证 Flutter 官方版、CPF-Flutter 的真实安装，以及公开的 Homebrew Tap。

## 在脚本中初始化 Shell

`fenv init` 在 `$(fenv root)/shims` 下创建或更新 `flutter` 和 `dart` 两个 shim，并输出 Shell 代码。执行这段代码后，shim 目录会排到 `PATH` 最前面。

初始化失败时，直接执行空输出仍可能返回成功。构建脚本应先检查初始化结果，失败时立即停止，避免误用其他 SDK。

```bash
fenv_init_script="$(fenv init bash)" || exit $?
eval "$fenv_init_script" || exit $?
unset fenv_init_script
```

使用 zsh 时，将第一行中的初始化命令换成 `fenv init zsh`。交互式 Shell 配置中不要加 `exit`。

[初始化测试](../tests/init-status.sh) 在 Bash 和 zsh 中验证初始化失败时脚本会保留错误码、跳过不完整的输出并保持 `PATH` 不变。测试还会检查问题修复后能否成功重试。

## SDK 安装校验

[flutter-build](../bin/flutter-build) 会锁定目标目录，按版本目录中记录的 Git 标签将 SDK 克隆到临时目录并校验提交。随后运行 Flutter 下载当前平台的二进制文件，再次检查两个启动脚本，最后将初始化成功的 SDK 移入 `$(fenv root)/versions`。

- **首次安装和复用**时，`bin/flutter` 和 `bin/dart` 都必须指向非空、可执行的普通文件。`bin` 目录本身不能是符号链接。启动脚本的符号链接必须是 Git 提交中记录的相对链接，且解析过程中的每一步都必须留在 SDK 内。
- **已有 SDK** 的[复用检查](../libexec/fenv-sdk-identity)会对照版本目录核验 Git 的 HEAD 提交和本地记录的远程仓库地址。提交不匹配和来源无法核实时会分别报错，并保留原有 SDK。这些检查无法发现所有未提交的改动。
- **运行命令**时，fenv 会检查托管 SDK 的两个启动脚本是否都指向非空的可执行文件，但会跳过 Git 校验。因此，即使 `fenv install` 拒绝复用，手动解压的 SDK、符号链接或镜像仓库仍可能正常使用。选择 `system` 时，fenv 只检查要运行的启动脚本。如果选中的文件为空，fenv 会报错并停止，不会尝试 `PATH` 中靠后的同名命令。

## 维护版本目录

[versions.tsv](../share/flutter-build/versions.tsv) 每行有三个字段，用 Tab 分隔。第一列是所有来源中唯一的标签。第二列是 HTTPS 仓库地址或本地 `file:///` 路径。第三列是由 40 个小写十六进制字符组成的 Git 提交 SHA。

如需测试自定义版本目录，将 `FLUTTER_BUILD_DEFINITIONS` 设为存放自定义 `versions.tsv` 的目录。以下命令只读取本地版本目录，不会下载 SDK。

```sh
bin/fenv install --list --source flutter
bin/fenv install --list-all --source ohos
bin/fenv latest --source ohos
```

列表按版本号排序。接管道或重定向时，每行输出版本号和来源，两列用 Tab 分隔。已确认缺少 `bin/dart` 的版本仍会出现在列表中，只有终端输出会显示相关提示。

### 更新内置版本目录

[更新工作流](../.github/workflows/update-versions.yml) 会从两个仓库获取 Git 标签，再运行 [tools/update-definitions](../tools/update-definitions)。如需在本地执行相同的更新，请联网后在仓库根目录运行以下命令。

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

更新只会新增标签。遇到已有标签缺失、仓库或提交变更、标签重名时，工具会报告冲突并保留原版本目录。请核对两份标签列表及上游记录后再重试。

### 核实旧版本

[no-dart.tsv](../share/flutter-build/no-dart.tsv) 只记录已确认缺少 `bin/dart` 的版本。在对应的 SDK 仓库中运行 `git ls-tree <commit> -- bin/flutter bin/dart`，检查该次提交的文件。确认缺少 `bin/dart` 后，从 `versions.tsv` 复制包含标签、仓库地址和提交的完整一行，避免影响使用相同标签的其他 SDK。
