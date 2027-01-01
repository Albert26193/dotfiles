# 四套环境共用的 Emacs

macOS 用 `open -a Emacs` 启动图形版，两种系统都能用 `emacs -nw` 在终端启动。按 `Esc` 回到 Evil 普通模式，再按空格停一下就能看到 which-key 菜单。`C-g` 取消当前操作，`C-x C-s` 保存，`C-x C-c` 退出。也可以用 `:w` 和 `:q`。

## 常用键

`SPC` 表示空格，`C-` 表示 Ctrl。普通模式和可视模式用 `SPC`，插入模式用 `C-c SPC`。

| 操作 | 按键 |
| --- | --- |
| 从 Project Manager 收藏和已知项目中切换 | `SPC p p` 或 `SPC P` |
| 直接选目录，记住识别到的项目 | `SPC p a` |
| 项目内找文件、切换缓冲区、打开目录 | `SPC p f`、`SPC p b`、`SPC p d` |
| 项目全文搜索、文件内搜索、文件符号 | `SPC /`、`SPC s s`、`SPC SPC` |
| 打开 Magit、查看差异、从差异跳回文件 | `SPC g s`、`SPC g d`、`SPC g g` |
| 上一处、下一处改动 | `SPC g p`、`SPC g n` |
| 行归属、文件历史、分支 | `SPC l b`、`SPC l h`、`SPC g b` |
| 运行工作区任务 | `SPC t` 或 `C-t` |
| 定义、旁开定义、引用、实现、文档 | `gd`、`gD`、`gr`、`gi`、`K` |
| 调用层级、调用方、被调用方 | `SPC R r`、`SPC R i`、`SPC R o` |
| 诊断列表、下一条、上一条 | `SPC e l`、`SPC e n`、`SPC e p` |
| 断点、启动 Dape、调试控制台 | `SPC D b`、`SPC D s`、`SPC D c` |
| 设为 1 至 4 列、最大化或还原 | `SPC 1` 至 `SPC 4`、`SPC w z` |
| 在第 N 个窗口显示或移动当前文件 | `SPC w N`、`SPC m N` |
| 复制相对路径、复制带位置的 Markdown | `SPC c`、`SPC k k` |
| 项目 shell、Claude Code、Codex、Pi | `SPC k s`、`SPC k c`、`SPC k x`、`SPC k a` |

在 Magit 状态页用 `Tab` 展开文件或区块，`s` 暂存，`u` 取消暂存，`c c` 写提交信息，`C-c C-c` 确认提交。`P` 打开推送菜单，`?` 看帮助，`q` 返回。

## 与 VS Code 的差异

- `SPC p` 用于项目管理。CodeMap、GitLens 热力图和扩展侧栏没有直接移植。`gf` 搜索选区或符号。`r` 用 Avy 跳转。
- 修改 VS Code Project Manager 的 `projects.json` 后，再次打开项目列表就会生效。common 和 work 分别使用各自的收藏。选择 SSH 收藏时才通过 TRAMP 连接，使用本机 SSH 配置。大型远程仓库可直接登录对应机器运行 `emacs -nw`。
- 本地 C/C++ 项目有 clangd 或 ccls 时自动启动 Eglot。其他语言可用 `M-x eglot`。Dape 需要对应的调试适配器。Agent 快捷键在本地项目中启动已安装的 CLI，选区会复制成 Markdown，需手动粘贴和发送。
- `SPC t` 优先读取项目根目录的 `.vscode/tasks.json`，缺失时使用 [11 项内置模板](../albert-scripts/assets/demo.vsc.json)。模板沿用 `~/.albert-scripts/bin/vsc-task`，远程任务也需要在执行机器上安装这些脚本。`vsc.get.branch` 和 `vsc.get.mergebase` 复制结果，`vsc.pick` 用 Emacs 选文件，笔记任务直接在 Emacs 打开文件。
- 支持带注释和尾逗号的 JSON、`shell` 和 `process`、常用工作区变量、`promptString`、`pickString`、`options.cwd` 和自定义 shell。普通命令可在运行前编辑。只运行可信项目中的任务。不支持 `dependsOn`、`options.env`、扩展任务提供器或 VS Code 的 `problemMatcher` 和面板布局。

## 新机器部署

四个目录 `mac-common`、`mac-work`、`linux-common`、`linux-work` 的 Brewfile 和 Dotbot 都指向这套配置。macOS 安装 `emacs-app`，Linux 安装 `emacs`。如果 Mac 已链接旧的 `emacs` formula，先用 `brew unlink emacs` 让出命令名。

在仓库根目录执行对应环境的完整部署。以下命令会安装该环境的全部 Brewfile 依赖并应用全部 Dotbot 链接。

```bash
profile=mac-common
brew bundle --file="$profile/Brewfile"
make link DIR="$profile"
```

`~/.emacs.d/init.el` 链到共享入口，`~/.emacs.d/projects.json` 链到该环境的收藏。已有 `~/.emacs` 会优先于 `init.el` 加载。首次交互启动从 GNU 和 NonGNU ELPA 安装缺少的包，失败后可用 `M-x albert-install-packages` 重试并重启。包和缓存留在本机。

首次启动完成后，在仓库根目录运行测试。

```bash
emacs -Q --batch -l emacs/init.el -l emacs/tests.el -f ert-run-tests-batch-and-exit
```
