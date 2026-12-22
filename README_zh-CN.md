# Poros

[English](README.md) · [日本語](README_ja.md) · [MIT](LICENSE) · [验证记录](verification/README.md)

Poros 可从 macOS 终端或通过将本地文件和承诺文件拖入浮动文件架来暂存内容，保存为仅供复制的即时快照。你可以将文件从文件架拖到任意应用，也可以运行 `poros put` 将文件复制到指定目录。Poros 从不监视或修改系统剪贴板。

Poros 最初是 hann-solo 的 [clip-scylf](https://github.com/hnsol/clip-scylf) 的分支。[GitHub 历史归档](https://github.com/curedbylethe/poros/tree/forge-history)保存了原 Poros 仓库的议题和拉取请求。

![Poros 演示：在 Yazi 中选择文件，按 ; y 暂存，打开浮动文件架，再将暂存的文件拖入 Finder](docs/assets/poros-demo.gif)

请在可信的单用户账户中处理本地普通文件。以同一用户身份运行的其他进程可以列出、复制或修改文件架中的内容。请保持「完全磁盘访问权限」关闭；从**桌面**、**文稿**或**下载**直接拖入文件时，macOS 可能会弹出 `Poros.app` 的单文件夹访问授权提示。有关原生拖放的验证范围，请参阅[验证记录](verification/README.md)。

## 环境要求

- macOS 13 或更高版本，且处于图形会话中
- Swift 5.9 或更高版本（通过 Xcode 或 Command Line Tools 提供）

## 使用 Homebrew 安装

```sh
brew tap curedbylethe/tap
brew install curedbylethe/tap/poros
```

Homebrew 7 可能会提示你先运行 `brew trust --formula curedbylethe/tap/poros`。Homebrew 配方会在本机编译 Poros，并对 `Poros.app` 进行临时签名（ad hoc）。如果 Homebrew 在升级或卸载时移除正在运行的可执行文件，Poros 会自动退出并清空文件架。如果升级后旧版本仍保留在磁盘上，请运行旧版本的 `poros quit`，或在菜单栏中选择 **Quit Poros**。

有关从源码构建、使用自定义目录、升级、移动 `Poros.app` 或卸载的说明，请参阅[安装与生命周期](docs/installation.md)。

## 试着传输第一个文件

1. 确认文件架至少还有一个空位，然后创建并暂存一个用完即可删除的测试文件。

   ```sh
   d=$(mktemp -d /private/tmp/poros.XXXXXXXX) || exit 1
   sample="sample ${d##*/}.txt"
   printf 'hello poros\n' > "$d/$sample"
   poros add -- "$d/$sample"
   printf '%s\n' "$sample"
   poros list --json
   ```

   `poros add` 会在后台启动 Poros，并在屏幕左下角打开浮动迷你面板。终端会保持焦点。
   在 JSON 输出中找到刚才打印的测试文件名，将对应的 `id` 值赋给变量 `id`。

   ```sh
   id='PASTE-SAMPLE-UUID-HERE'
   ```

2. 使用浮动文件架或命令行传输测试文件。
   - **从迷你面板拖出文件**：点击迷你面板或运行 `poros show`，打开传输清单（**Transfer manifest**）。选中测试文件所在的行，再将它拖出。
   - **通过命令行复制**：
     ```sh
     mkdir "$d/export"
     poros put "$id" --to "$d/export"
     ```
3. 删除测试文件的快照和临时目录。

   ```sh
   poros remove "$id"
   rm -rf "$d"
   ```

运行 `poros add` 或拖入暂存后，编辑、重命名或删除原文件都不会改变已暂存的快照。你也可以将本地文件或来自 Mail、Photos、Safari 等应用的承诺文件拖到传输清单（**Transfer manifest**）或迷你面板（文件架为空时可通过菜单栏 **Show mini window** 打开）中暂存。清空文件架或退出 Poros 会删除暂存的快照，原文件保持原样。

## 按读者分类的文档

### 初次使用与日常操作

- [命令行与文件架参考](docs/cli-reference.md)涵盖所有命令、`add` 和 `put` 的选择语法、浮动面板控件、快照限制及退出码。
- [安装与生命周期](docs/installation.md)涵盖从源码构建、`./install.sh`、环境变量、升级、移动 `Poros.app` 及卸载。
- [Yazi 集成](examples/yazi/README.md)介绍安装、`doctor` 诊断，以及 Yazi 26.9.1 的 Yank 和 Put 快捷键。

### 集成开发者

- [终端工作流与集成](docs/integrations.md)介绍安全的 shell 管道、静态 shell 补全、Helix 注意事项及外部适配器编写指南。
- [Yazi 集成](examples/yazi/README.md)介绍随应用打包的插件架构、`install` 和 `doctor` 的行为，以及 Yank 和 Put 快捷键。

### 贡献者

- [架构与安全模型](docs/architecture.md)介绍由 CLI 负责的快照暂存、文件架生命周期、第 4 版 IPC 协议、通过 `SCM_RIGHTS` 传递文件描述符，以及现有的信任边界。
- [贡献与验证](docs/contributing.md)介绍仓库布局、设计约束、构建与签名步骤，以及自动和手动验证。
- [验证记录](verification/README.md)、[架构决策记录](verification/decision-record.md)和 [GUI 改版说明](verification/GUI-REDESIGN.md)。

本项目源自 hann-solo 的 ClipScylf，采用 [MIT 许可证](LICENSE)。
