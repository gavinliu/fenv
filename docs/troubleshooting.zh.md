# fenv 故障排查

[返回 README](../README.zh.md) · [English](troubleshooting.md)

## Flutter 或 Dart 版本不对

在出现问题的项目目录中运行以下命令。

```sh
fenv version
command -v flutter
command -v dart
fenv which flutter
fenv which dart
```

| 检查项 | 预期结果 | 如果不符合预期 |
| --- | --- | --- |
| `fenv version` | 显示当前版本及配置来源 | 用 `fenv shell --unset` 取消不需要的终端设置。检查最近的 `.flutter-version` 和 `fenv global` 设置的默认版本。 |
| `command -v` | 两个命令都指向 `$(fenv root)/shims` | 将 [Shell 初始化命令](../README.zh.md#配置-shell) 放在其他修改 `PATH` 的命令之后，再打开新终端。 |
| `fenv which` | 对于托管 SDK，两个路径都以 `$(fenv root)/versions/<版本号>/bin/` 开头 | 用 `fenv versions` 查看已安装的 SDK。如缺少当前选中的版本，运行 `fenv install`。 |

如果切换目录后已安装的版本列表也变了，请检查 `fenv root`。在 Shell 初始化前将 `FENV_ROOT` 设为绝对路径，默认值为 `"$HOME/.fenv"`。

## 版本文件无效

只有当前目录中没有 `.flutter-version` 时，fenv 才继续向上查找。遇到同名目录、失效的符号链接或不可读文件时，查找会停止。指向可读版本文件的符号链接可以正常使用。

检查报错中的路径。版本文件应为纯文本，只写一个版本号。如需重写损坏的文件，在文件所在目录运行 `fenv local <版本号>`。重写用户默认版本可用 `fenv global <版本号>`。如果路径指向目录或符号链接，先检查其内容或目标。

版本文件中的 NUL（空字节）会中止版本选择。普通卸载会检查项目和全局版本文件，提醒你哪些配置仍在使用该 SDK。即使用了 `--force` 或设置了终端版本，只要任一文件含 NUL，卸载就会停止。`fenv uninstall --cleanup` 跳过这两项检查。

版本配置无效时，`fenv versions` 仍会在标准输出中列出已安装的 SDK，在标准错误中显示警告，不标记当前版本。只要列表读取成功，退出码就是 0。修正配置前，依赖当前版本的 `fenv version`、`fenv which` 和 `fenv exec` 仍会失败。

## IDE 找不到 SDK

在项目目录运行 `fenv prefix`，将输出的 SDK 目录填入 IDE。`fenv which flutter` 输出的是可执行文件路径。

`fenv prefix system` 会沿符号链接查找可执行的 `bin/flutter` 和 `packages/flutter/pubspec.yaml`，无需启动 Flutter。它不验证 SDK 来源，也不要求存在 `bin/dart`。如果包装脚本隐藏了 SDK 路径，请将 SDK 自身的 `bin` 目录加入 `PATH`。选用 `system` 时，`fenv which flutter` 和 `fenv exec flutter` 仍按 `PATH` 查找命令。

## 找不到版本或缺少 Dart 启动脚本

`fenv install --list-all` 会读取 fenv 自带的版本目录，包含预发布版。找不到新标签时，请先[更新 fenv](../README.zh.md#更新-fenv) 再查一次。

部分旧版 Flutter（如 1.17.5）缺少 `bin/dart`。终端列表会为已确认的版本标注 `[not installable: no bin/dart]`。安装命令不会补全这些版本，手动指定时也会在克隆前停止。可改用同时提供两个启动脚本的版本，如 1.20.0。如果旧 SDK 已在 `PATH` 上，可用以下命令运行它的 Flutter。

```sh
FENV_VERSION=system fenv exec flutter --version
```

## 安装时提示 SDK 不完整或无法复用

1. 检查报错中的目录，通常是 `$(fenv root)/versions/<版本号>`。`bin/flutter` 和 `bin/dart` 都应指向非空的可执行文件。
2. 如果提示 Git 提交不匹配或无法核实来源，检查是否手动升级过 SDK 或使用了镜像仓库。fenv 会保留原有 SDK。详见[安装校验](development.zh.md#sdk-安装校验)。
3. 如需重新安装，先保存本地改动并确认没有任务使用该 SDK。只移走受影响的 SDK 目录，再运行 `fenv install <版本号>`。

## 安装或卸载时等待锁

同一版本的安装和卸载共用一把锁。已有任务运行时，请等待它结束。遇到权限错误，请检查报错中目录的写权限。

### 强制中断后如何恢复

断电或 `SIGKILL` 可能留下版本锁。安装中断时还可能留下临时目录。fenv 不会自动清理这些残留。

1. 暂停该版本的新任务。检查原任务、Git 和 Flutter 子进程，以及排队中的安装或卸载任务。多台机器共享目录时，逐台确认。PID 可能不可见或已被复用。**无法确认所有任务都已停止时，请保留原锁。**
2. 再次核对报错中的锁路径。**只将确认失效的锁目录**移到新的备份位置，保留已安装的 SDK，再重试中断的操作。
3. 旧临时目录不影响重试。如需辨认，请核对原安装日志中 `Staging Flutter` 一行的版本号、PID 和完整路径，该行输出到标准错误。缺少日志或归属不明时请保留，切勿批量删除 `.install.*`。

## 卸载后仍有残留

先解决报错中的权限或读写问题，再运行 `fenv uninstall --cleanup <版本号>`。在非交互式脚本中使用 `fenv uninstall --cleanup --force <版本号>`。

清理前可以重新安装。清理命令只删除上次卸载时已移出的文件，保留新装的 SDK。再次正常卸载前需要先完成清理。如果 fenv 提示无法识别某个目录，请单独检查，切勿批量删除隐藏目录。
