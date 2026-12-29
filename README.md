<p align="center">
  <img src="docs/assets/caveman.png" alt="漫画：原始人在山洞里用一台老电脑写 Verilog" width="520">
</p>

<h1 align="center">Cavim</h1>

<p align="center">
  <b>离线 gvim 里的 SystemVerilog IDE</b>
</p>

<p align="center">
  cave + vim：给还在钻木取火的 Verilog 工程师，削一根顺手的木棍。
</p>

<p align="center">
  <a href="#演示">演示</a>
  ·
  <a href="#功能">功能</a>
  ·
  <a href="#和-neovim-版的区别">和 Neovim 版的区别</a>
  ·
  <a href="#安装">安装</a>
  ·
  <a href="#上手">上手</a>
  ·
  <a href="docs/MANUAL.md">使用手册</a>
</p>

Cavim 是 [LazyVerilog](https://github.com/lazyverilog/LazyVerilog) 语言服务的 gvim 客户端，面向不能上网、没有 root 权限的 CentOS / RHEL 7 工作站。写代码、连线、追信号、看层次、跑 VCS / SpyGlass / Verdi，都在 gvim 里完成。

<p align="center">
  <img src="docs/assets/inst.gif" alt="例化 FIFO：填好全部端口，再补上缺失的信号声明" width="760">
</p>

<p align="center">
  <sub><code>:cvinst FIFO</code> 填好全部端口，<code>:cvautowire</code> 补上缺失的声明</sub>
</p>

## 演示

<details>
<summary><b>跨层次连线</b>　<code>:cvconnect</code></summary>

指定起点和终点，中间各层的端口和连线自动补齐。先预览，确认后才改文件。

![跨层次连线](docs/assets/connect.gif)

</details>

<details>
<summary><b>模块端口改了，批量更新例化</b>　<code>:cvupdate</code></summary>

![批量更新例化](docs/assets/update.gif)

</details>

<details>
<summary><b>追踪信号</b>　<code>:cvcone</code></summary>

沿组合逻辑向两边追，到寄存器或锁存器为止。回车跳到源码。

![追踪信号](docs/assets/cone.gif)

</details>

<details>
<summary><b>展开后的设计层次</b>　<code>:cvtreeelab</code></summary>

![设计层次树](docs/assets/tree.gif)

</details>

<details>
<summary><b>两个实例的连线表</b>　<code>:cvinterface</code></summary>

![两个实例的连线表](docs/assets/interface.png)

</details>

<details>
<summary><b>格式化</b>　<code>:cvformat</code></summary>

![格式化](docs/assets/format.gif)

</details>

<details>
<summary><b>lint</b>　<code>:cvlint</code></summary>

![lint](docs/assets/lint.gif)

</details>

<details>
<summary><b>忘了命令名</b>　<code>:cv</code></summary>

列出全部命令，输入文字过滤，回车执行。

![命令菜单](docs/assets/menu.gif)

</details>

## 功能

| 功能 | 命令或按键 | 说明 |
|---|---|---|
| 补全、悬停、签名帮助 | 输入时、`Ctrl-Space`、`K` | 模块、端口、信号、宏、系统任务 |
| 跳转、引用、重命名 | `gd`、`gr`、`<leader>rn` | 重命名覆盖整个工程，包括没有打开的文件 |
| 例化模块 | `:cvinst` | 按端口表填好全部端口 |
| 自动生成 | `:cvautowire`、`:cvaction` | AutoWire、AutoInst、AutoArg、AutoFunc、AutoFF |
| 连线 | `:cvconnect`、`:cvinterface` | 跨层次连接单个端口；并排查看两个实例，在表里接线和断开 |
| 接口组连线 | `:cvconnectgroup` | 按前缀连接一组端口，核对方向、类型和位宽 |
| 批量更新例化 | `:cvimpact`、`:cvupdate` | 列出端口改动影响到的例化，选择后一起更新 |
| 撤销 | `:cvundo` | 连线和批量更新涉及的文件一起恢复 |
| 设计层次 | `:cvtree`、`:cvtreeelab` | 按源码，或按参数展开后的实例 |
| 追踪信号 | `:cvdriver`、`:cvload`、`:cvcone` | 直接驱动、直接负载、整个组合逻辑锥 |
| 格式化 | `:cvformat` | 端口、声明、赋值对齐，规则写在 `lazyverilog.toml` |
| lint | `:cvlint`、`:cvlintall`、`:cvlintnew` | 当前文件、整个工程、只看新增 |
| VCS、SpyGlass | `:vcs`、`:spyglass` | 后台运行，结果进 quickfix |
| Verdi | `:verdi`、`:cvwave` | 和 gvim 互相跳转，把信号加入波形 |

连线、批量更新和补全声明都先给出预览，确认后才写入。完整的命令表见[使用手册](docs/MANUAL.md#使用)。

## 和 Neovim 版的区别

对照的是 LazyVerilog v2.3.2 的 Neovim 插件，逐项说明见[功能对照](docs/PARITY.md)。

| | Cavim | LazyVerilog Neovim 版 |
|---|---|---|
| 编辑器 | Vim 9，离线包自带 9.2 | Neovim 0.11 以上 |
| CentOS / RHEL 7 离线包 | ✅ | — |
| 补全、跳转、重命名、格式化、lint | ✅ | ✅ |
| 自动例化、自动声明 | ✅ | ✅ |
| 跨层次连线、模块层次树 | ✅ | ✅ |
| 参数展开后的层次树 | ✅ | — |
| 信号追踪 | ✅ | — |
| 接口组连线、批量更新例化 | ✅ | — |
| lint 基线比较 | ✅ | — |
| VCS、SpyGlass、Verdi | ✅ | — |

能用 Neovim 或 VS Code 的话，建议也看看[上游项目](https://github.com/lazyverilog/LazyVerilog)。

## 安装

### 离线包（CentOS / RHEL 7，x86_64）

从 [Releases](https://github.com/chengsongime/cavim/releases) 下载，约 25 MB（装好后约 60 MB），拷到工作站上：

```sh
tar xzf cavim-el7-*.tar.gz
cd cavim-el7-*/
./install.sh
source ~/.cshrc; rehash    # 只在当前终端需要；bash：source ~/.bashrc
cavim your_design.sv       # 打开 gvim
```

默认装到 `~/.local/cavim`，命令链接放在 `~/bin`，不改动系统自带的 Vim。`~/bin` 会写进 `~/.bashrc`、`~/.cshrc` 的 PATH（一段带标记的内容，卸载时删除；`--no-path` 不写）。`cavim-doctor` 检查安装是否正常，`cavim-selftest` 跑完整的功能测试，约 2 分钟；加 `--eda` 时连真实的 VCS、SpyGlass、Verdi 一起测。

### 从源码安装（Debian / Ubuntu，Vim 9.0 以上）

```sh
git clone https://github.com/chengsongime/cavim.git
cd cavim
./scripts/install.sh
```

再在 `~/.vimrc` 里加一行 `packadd lsp`。

这样装的是上游发布的语言服务，没有展开后的层次树、信号追踪、接口组连线和批量更新。需要这些功能时，请用离线包。

### 卸载

离线包：

```sh
~/.local/cavim/current/uninstall.sh
```

它删除各版本的安装目录、`~/bin` 里的命令链接、启动文件里的 PATH 设置和随包字体，不动 `~/.vimrc`、系统自带的 Vim 和你的工程。安装时用 `--prefix` 指定了别的目录，就运行那个目录下的 `current/uninstall.sh`。

从源码安装的：

```sh
rm ~/.vim/pack/plugins/start/cavim        # 只是链接，不会删除仓库
rm -rf ~/.vim/pack/plugins/opt/lsp        # LSP 客户端，别的插件在用就留着
rm ~/.local/bin/lazyverilog-lsp           # 语言服务
```

再删掉 `~/.vimrc` 里的 `packadd lsp`。

两种方式都会保留个人数据，重装后可以接着用。确定不要了再手动删除：

| 位置 | 内容 |
|---|---|
| `~/.local/share/cavim` | 信号收藏、lint 基线、Verdi 设置 |
| `~/.cache/cavim` | 撤销历史 |
| `~/.cache/lazyverilog` | 没有配置文件的工程的索引 |
| 工程里的 `.cache/lazyverilog` | 索引、VCS 和 SpyGlass 的运行结果 |

### 退回旧版本

装新版本不会删除旧版本，运行旧版本自己的 `install.sh` 就切回去，设置和收藏都还在：

```sh
ls ~/.local/cavim
~/.local/cavim/cavim-el7-旧版本号/install.sh
```

然后重新打开 gvim。安装时用过 `--prefix`、`--bindir` 的，要带上同样的参数。

### 配置工程

在工程里运行 `:cvprojectnew`，会生成一份 `lazyverilog.toml`。把 `vcode` 指向现有的 filelist：

```toml
[design]
vcode = "sim/filelist.f"
```

想先试用，可以打开 `demo/rtl/chip_top.sv`，这个示例工程已经配置好了，仓库和离线包的插件目录里都有。

VCS、SpyGlass 和 Verdi 需要先在 `PATH` 里。担心格式化影响现有代码，可以先用 [`cavim-format-check`](docs/MANUAL.md#内网离线包centos--rhel-7) 在副本上检查，它不修改原文件。

## 上手

已经有一个 RTL 工程，装好之后这样开始：

```sh
source EDA环境脚本                # vcs、spyglass、verdi 要在 PATH 里
cd 工程根目录
cavim rtl/chip_top.sv
```

在 gvim 里依次运行：

| 步骤 | 命令 | 说明 |
|---|---|---|
| 1 | `:cvprojectnew` | 生成 `lazyverilog.toml`，在里面填上 filelist（`vcode`）和顶层模块（`top`） |
| 2 | `:cvproject` | 检查配置，没有 `Check` 一节就说明文件都找到了 |
| 3 | `:cvlintall` | 检查整个工程，回车跳到代码 |
| 4 | `:cvtreeelab` | 看设计层次，回车跳到代码 |
| 5 | `:vcs` | 跑 VCS，结果进列表，回车跳到出错的行 |

忘了命令时运行 `:cv`，从菜单里找。

没有 filelist 怎么生成、第一次检查冒出上千条怎么办、怎么读代码和写代码，见[从一个已有的 RTL 工程开始](docs/QUICKSTART.md)。

## 使用规则

- 每次自动生成代码或跨文件修改（重命名、连线、批量更新）之后，看一遍改动（`git diff`），再用 VCS 编译。
- `:cvlint` 不代替 SpyGlass、CDC 和综合的检查。
- 碰到问题，按[报告问题](docs/QUICKSTART.md#报告问题)收集信息，写到 [Issues](https://github.com/chengsongime/cavim/issues)。那里是公开的，不要贴公司的 RTL、工具日志和报告。

## 文档

- [上手：从一个已有的 RTL 工程开始](docs/QUICKSTART.md)
- [已知问题](docs/KNOWN_ISSUES.md)、[更新记录](docs/CHANGELOG.md)
- [使用手册](docs/MANUAL.md)：全部命令、按键和选项
- [命令改名对照](docs/MANUAL.md#命令改名2026-12-24)、[从 lazyverilog-gvim 升级](docs/MANUAL.md#从-lazyverilog-gvim-升级)
- [附带插件](docs/EXTRAS.md)：对齐、标记、代码模板等
- [RTL 编码规范](docs/RTL_STYLE.md)
- [功能对照](docs/PARITY.md)、[架构](docs/ARCHITECTURE.md)、[测试、编译和打包](docs/BUILD.md)

## 致谢与许可证

语言服务来自 [LazyVerilog](https://github.com/lazyverilog/LazyVerilog)，LSP 客户端是 [yegappan/lsp](https://github.com/yegappan/lsp)。Cavim 独立维护，不是 LazyVerilog 的官方版本。

本项目采用 [MIT 许可证](LICENSE)。仓库和离线包里的第三方代码各按自己的许可证，见[第三方代码和许可证](THIRD_PARTY_NOTICES.md)。
