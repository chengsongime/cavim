# 上手：从一个已有的 RTL 工程开始

手里有一个 RTL 工程，照下面做一遍就能用起来。命令和输出都来自一次实际操作：离线包，加上开源处理器 [biRISC-V](https://github.com/ultraembedded/biriscv)（四十来个 Verilog 文件，没有自带 filelist，顶层是 `riscv_top`）。换成你的工程时，改掉文件名和顶层名即可。

先记住一个命令：**`:cv`** 列出全部命令和中文说明，输入文字过滤，回车执行。后面忘了哪个命令，都可以从这里找。

[1 安装](#1-安装) · [2 准备 filelist](#2-准备-filelist) · [3 建工程配置](#3-建工程配置) · [4 调整检查规则](#4-调整检查规则) · [5 读代码](#5-读代码) · [6 写代码](#6-写代码) · [7 跑 VCS、SpyGlass、Verdi](#7-跑-vcsspyglassverdi) · [使用规则](#使用规则) · [遇到问题](#遇到问题) · [报告问题](#报告问题) · [退回旧版本](#退回旧版本)

有哪些已知的问题，见[已知问题](KNOWN_ISSUES.md)；每一版改了什么，见[更新记录](CHANGELOG.md)。

## 1 安装

```sh
tar xzf cavim-el7-*.tar.gz
cd cavim-el7-*/
./install.sh
```

输出里有 `doctor: all checks passed` 就装好了；最后一行是本文件的位置。**新开一个终端**，`cavim` 命令就能用。

以后每次启动按这个顺序，在同一个终端里做：

```sh
source EDA环境脚本            # 让 vcs、spyglass、verdi 进 PATH，设好 filelist 里用到的环境变量
cd ~/biriscv                  # 工程根目录
cavim src/top/riscv_top.v
```

gvim 只能看到启动那一刻的环境变量，启动之后再 source 不起作用。

## 2 准备 filelist

**已经有 filelist**（跑 VCS 用的 `.f`）：直接用，跳到第 3 步。

**没有 filelist**：在工程根目录生成一个。

```sh
echo '+incdir+src/core' > files.f
find src -name '*.v' -o -name '*.sv' | sort >> files.f
```

- `+incdir+` 写头文件所在的目录，有几个写几行。用 `find src -name '*.vh' -o -name '*.svh' -o -name '*defs.v'` 可以找到它们。
- 有 `package` 的工程，把 package 文件移到最前面，VCS 按顺序编译。
- 打开看一眼，删掉不属于这个设计的文件，比如另一套测试平台、FPGA 专用的顶层。

## 3 建工程配置

在 gvim 里打开工程的任意一个 RTL 文件，运行：

```vim
:cvprojectnew
```

按 `y` 确认；根目录和下一级目录里有好几个 `.f` 时，接着从列表里选一个。工程根目录下会多一个 `lazyverilog.toml`，并且已经打开。缩进宽度、模块体是否缩进按工程现有的代码填写，底部的提示写着测到了什么。

检查 `vcode`，再填上顶层模块名：

```toml
[design]
vcode = "files.f"
top = "riscv_top"
```

文件里有两行被注释的 `# top = …`，改 `[design]` 下面的第一行，另一行属于后面的 `[profile.syn]` 示例，不要动。

filelist 里的路径如果是相对仿真目录写的（平时要先 `cd sim/work` 再跑 `vcs -f`），再加一行 `run_dir = "sim/work"`（路径从 filelist 所在目录算起时已经自动写好）。

保存，回到 RTL 文件，检查配置：

```vim
:cvproject
```

下方窗口列出源文件数、include 目录和找到的 EDA 工具。**没有 `Check` 一节，就说明文件都找到了。** 有的话，里面写着哪个文件或环境变量缺失，改好再看一次。

> 关掉下方窗口：先按 `Ctrl-W` 再按 `j` 跳进去，然后 `:q`。光标还在代码里时输入 `:q`，关掉的是代码窗口。

## 4 调整检查规则

检查整个工程：

```vim
:cvlintall
```

第一次的数量可能很吓人，这个例子有一千两百多条。大部分来自默认的编码规范（模块名大写、例化名以 `U_` 开头、寄存器赋值写 `#DLY`），不是代码有错。已有工程不按这套规范写，就在 `lazyverilog.toml` 里找到这三项，改成 `false`：

```toml
[lint.style]
trailing_whitespace = false     # 行尾空格

[lint.naming]
enable = false                  # 命名规则

[lint.statement]
register_delay = false          # <= #DLY
```

保存后再运行 `:cvlintall`，这个例子只剩 47 条：17 个错误是信号先使用后声明，其余是位宽截断、有无符号比较、`case` 缺 `default` 一类。在列表里按回车跳到代码，`:cn`、`:cp` 走下一条和上一条，`:cclose` 关闭列表。

**老问题暂时不改，只看新引入的：**

1. `:cvlintbaseline` 记下现在的全部问题，做一次。
2. 以后用 `:cvlintnew`，只列新增的。

改动 `lazyverilog.toml` 里 `[design]`、`[profile.*]` 或 `[lint*]` 的设置之后，要重新做一次 `:cvlintbaseline`。只改 filelist 不用。

到这里配置就完成了，以后打开这个工程不用再做。`lazyverilog.toml` 和 `files.f` 可以提交到版本库，同事直接能用；`.cache/` 目录不要提交。

## 5 读代码

| 想做什么 | 怎么做 |
|---|---|
| 看设计层次 | 在顶层文件里运行 `:cvtreeelab`，按 `Ctrl-W` 再按 `l` 进到右边的层次窗口。回车跳到代码，`Y` 复制实例路径，`q` 关闭 |
| 跳到模块或信号的定义 | 光标放上去按 `gd`，`Ctrl-O` 回来 |
| 看类型和位宽 | `K`，按 `Esc` 关掉弹窗 |
| 看信号在哪里用到 | `gr`，回车跳转，`:lclose` 关闭 |
| 找谁驱动了它 | 光标放在信号上，`:cvdriver` |
| 找谁用了它 | 光标放在信号上，`:cvload` |
| 一直追到寄存器 | 光标放在信号上，`:cvcone` |

试一下：打开 `src/core/biriscv_exec.v`，用 `/alu_p_w` 找到这个信号，运行 `:cvcone`。这个模块被例化了两次，所以先问是 `u_exec0` 还是 `u_exec1`，选好后逐级列出它的来源，一直穿过层次进到 `biriscv_alu` 里面。列表用 `:lclose` 关闭。

## 6 写代码

以新建一个例化了 ALU 的模块为例：

1. 新建 `src/top/my_wrap.v`，打开就是写好模块名的模板。光标停在可填的字段上，直接打字就替换它，`<Tab>` 到下一个；要输入 `:` 命令先按 `<Esc>`。删掉不要的端口，保存，再运行 `:cvprojectadd`，把它加进 `files.f`。
2. 光标放在模块里的空行，运行 `:cvinst biriscv_alu`，填好全部端口：

   ```verilog
   biriscv_alu U_BIRISCV_ALU (
       .alu_op_i(alu_op_i),
       .alu_a_i (alu_a_i ),
       .alu_b_i (alu_b_i ),
       .alu_p_o (alu_p_o )
   );
   ```

   由别的参数算出来的参数（如 `ADDR_DEPTH = $clog2(DEPTH)`）不写进例化，提示里会说明。例化已经写了一部分时，把光标放在它上面，用 `:cvaction` 选 AutoInst，只补缺的端口，写好的不动。

3. `:cvautowire`：为例化的输出补上声明。先显示预览 `wire [31:0] alu_p_o;`，按 `y` 写入。输入由你自己连接或声明。
4. `:cvformat`：对齐整个文件；选中几行再运行，只格式化这几行。
5. 保存，然后 `:cvlint` 检查当前文件。忘了连接的输入会列在这里。

**补全和代码模板**　打字时自动弹出补全菜单，注释里不弹：

- 用 `↓` 或 `Ctrl-N` 选中一项，按回车确认；也可以按 `Ctrl-Space` 直接选中第一项再回车。没有选中时，回车照常换行。`Ctrl-E` 关掉菜单。信号名、模块名、结构体成员（`req_i.` 之后）都可以补全。
- 不想自动弹出：在 `~/.vimrc` 里写 `let g:cavim = {'auto_complete': 0}`，要用时按 `Ctrl-Space`。
- 输入模板名，按 `Ctrl-J` 展开，例如 `ffar` 是带异步复位的 `always_ff`，`fsm` 是状态机。`Tab` 跳到下一个要填的地方。全部模板见[附带插件](EXTRAS.md#代码模板)。

改了模块端口之后，运行 `:cvimpact` 看哪些例化受影响，`:cvupdate` 一起更新，不满意用 `:cvundo` 恢复。

编辑时只标出语法和规则问题，不在后台编译。未声明的信号、位宽、端口不匹配要运行 `:cvlint` 才会检查。写完一段运行一次就好。

`:cvformat` 默认只在你运行时才改文件。

## 7 跑 VCS、SpyGlass、Verdi

工具用的是同一份 filelist，不用另外配置：

| 命令 | 作用 |
|---|---|
| `:vcs` | 编译和 lint，结果进列表 |
| `:spyglass` | 运行 `lint/lint_rtl`，结果进列表 |
| `:verdi` | 打开 Verdi，定位到光标所在的行 |

都在后台运行，可以接着写代码。跑完底部显示一行总结：

```
VCS: 7 error(s), 11 warning(s), 0 info (exit 255)
```

`:cvnew tb` 写的 testbench 在 `` `ifdef FSDB_DUMP `` 里写波形。要得到 FSDB，这样编译，再运行 `simv`：

```vim
:vcs +define+FSDB_DUMP -debug_access+all -kdb
```

只写 `+define+FSDB_DUMP` 会报 `$fsdbDumpfile` 未定义。没有 `-debug_access` 的旧版 VCS（2014 年前后）在 `[eda] vcs_args`（见下）里加 `"-debug_pp", "-P", "$VERDI_HOME/share/PLI/VCS/LINUX64/novas.tab", "$VERDI_HOME/share/PLI/VCS/LINUX64/pli.a"`。

列表的用法和 lint 一样，回车跳到出错的行。`:vcslog` 打开已有的 VCS 日志，自己的脚本跑出来的也可以：`:vcslog sim/vcs.log`。

顶层默认由 VCS 和 Verdi 自己识别，SpyGlass 用 `[design]` 的 `top`。要指定顶层或改参数，写在同一个 `lazyverilog.toml` 里，不用动 `~/.vimrc`：

```toml
[eda]
top = "tb_top"          # VCS、Verdi 的 -top
vcs_args = ["-full64", "-sverilog", "+lint=all,noNS", "-timescale=1ns/1ps"]   # 整个替换默认参数，这里就是默认的几项
```

保存后下次运行就生效，`:cvproject` 末尾的 `Tools` 显示各工具实际用的顶层。全部选项见[使用手册](MANUAL.md#工程的-eda-选项)。

## 每天的用法

```
source 环境脚本 → cd 工程 → cavim 文件
改代码 → :cvformat → :w → :cvlintnew → :vcs
```

## 使用规则

1. 每次自动生成代码（例化、补声明、连线）或跨文件修改（重命名、批量更新）之后，看一遍改动（`git diff`），再用 VCS 编译。
2. `:cvlint` 没有报告，不等于没有问题。它不代替 SpyGlass、CDC 和综合的检查。
3. 大改之前先提交到版本库。改错了，先用 `:cvundo`，再用版本库恢复。

## 遇到问题

| 看到什么 | 怎么办 |
|---|---|
| `cavim: command not found` | 新开终端，或者 `source ~/.cshrc; rehash`（bash：`source ~/.bashrc`） |
| `gcavim: command not found`，以前的版本能用 | 现在只有 `cavim` 一个命令，它打开 gvim。自己写的别名和脚本里的 `gcavim` 要改 |
| `cavim: cannot open a window, …` | 在图形桌面（如 VNC）的终端里启动，或者用 `ssh -X` 登录 |
| `no lazyverilog.toml: :cvprojectnew writes one; …` | 还没建工程配置，做第 3 步 |
| `:cvproject` 里有 `Check` | 按提示补文件。环境变量没设的，退出 gvim，source 之后重新启动 |
| `lazyverilog.toml parse error at line N` | 配置文件第 N 行写错了。`cannot redefine existing string 'top'` 是写了两个 `top`，删掉一个 |
| `the cursor is not inside a module` | 文件里有多个模块，光标不在任何一个里面，移到要用的模块里再运行 |
| 大量文件找不到，但 VCS 能跑 | 路径是相对仿真目录写的，在 `[design]` 里加 `run_dir` |
| `… set [design].top` | 填上顶层模块名 |
| lint 有上千条 | 按第 4 步关掉不适用的规则 |
| `no baseline for this project/configuration` | 还没有做过，或 `[design]`、`[lint*]` 的设置变过：运行 `:cvlintbaseline` |
| `no top given: …` | VCS 把没有被例化的模块都当成了顶层：在 `lazyverilog.toml` 的 `[eda]` 里写 `top = "顶层模块名"` |
| 找不到 `vcs`、`spyglass`、`verdi` | 退出 gvim，source EDA 环境脚本后，在同一个终端启动 |
| VCS 没跑起来，看不出原因 | 看底部那行总结，再用 `:vcslog` 打开日志 |
| 启动或界面不正常 | 在终端运行 `cavim-doctor` |
| 怀疑和自己装的 Vim 插件冲突 | 用 `cavim --alone top.sv` 启动，不读 `~/.vimrc` 和 `~/.vim`，看问题还在不在 |

更多的见[已知问题](KNOWN_ISSUES.md)。全部命令和选项见[使用手册](MANUAL.md)。

## 报告问题

写到 [github.com/chengsongime/cavim/issues](https://github.com/chengsongime/cavim/issues)。写清楚：做了什么，看到什么，本来应该是什么。再附上这些文字：

| 内容 | 怎么得到 |
|---|---|
| 版本和安装情况 | 在终端运行 `cavim-doctor`，复制全部输出 |
| 工程和语言服务的状态 | 在 Vim 里运行 `:cvinfo`，复制窗口里的内容 |
| 出过的提示 | 在 Vim 里运行 `:messages` |
| 底部最后一行提示 | 直接抄下来或截图 |

那个网页是公开的，谁都能看到。这些输出里有用户名、文件路径、模块名和报错的文字，发之前看一遍，改掉不能公开的。

**不要贴公司的 RTL、工具日志和报告**：`vcs.log`、SpyGlass 报告、`.v` 和 `.sv` 文件、撤销历史（`~/.cache/cavim`）都可能带设计内容。需要时，另写一个能重现问题的小例子，里面不要有真实的模块名和信号名。

如果是“没有提示就改错了 RTL”、Vim 退出或者卡住超过 10 秒，先停下来，保留现场，马上报告。

## 退回旧版本

装新版本不会删除旧版本，都在 `~/.local/cavim` 下面。退回去就是运行旧版本自己的 `install.sh`：

```sh
ls ~/.local/cavim                                   # 看有哪些版本
~/.local/cavim/cavim-el7-旧版本号/install.sh        # 切到这个版本
cavim-doctor                                        # 核对版本
```

然后关掉所有 gvim，重新打开。几秒钟完成，不用联网。设置（`~/.vimrc`）、收藏、lint 基线和撤销历史都还在。安装时用过 `--prefix`、`--bindir` 的，这次也要带上同样的参数。旧目录已经删掉的，解压旧的离线包，运行里面的 `install.sh`。

要回到新版本，运行新版本目录里的 `install.sh`。

卸载会删掉全部版本，见包内 `README.txt`。
