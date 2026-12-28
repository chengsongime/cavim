# 已知问题

这里写用 Cavim 时会碰到的问题和绕法，按当前这一版整理。修好的不列。装的是哪一版，看 `cavim-doctor` 的输出。

碰到表里没有的问题，按[报告问题](QUICKSTART.md#报告问题)写到 [Issues](https://github.com/chengsongime/cavim/issues)。那里是公开的，不要贴公司的 RTL、工具日志和报告。

[没有验证过的](#没有验证过的) · [检查](#检查) · [重命名、跳转](#重命名跳转) · [写代码和格式化](#写代码和格式化) · [连线](#连线) · [VCS、SpyGlass、Verdi](#vcsspyglassverdi) · [终端、窗口和文件](#终端窗口和文件) · [安全](#安全)

## 没有验证过的

| 情况 | 怎么办 |
|---|---|
| VCS、SpyGlass、Verdi 只在 2022 年的版本上试过，更早的版本没有试过。日志格式不同时，列表可能缺条目 | 看底部的总结行，再用 `:vcslog`、`:spyglasslog` 打开日志核对。列表不对时，报告问题，附上总结行 |
| 只在 CentOS 7.9 上完整测过，没有在真实的 RHEL 7.0 机器上试过 | 装好后先运行 `cavim-doctor`，再运行 `cavim-selftest` |
| 工程或家目录在 NFS 上、磁盘写满、超出配额，都没有测过 | 没有绕法。大改之前先提交到版本库 |
| `~/.vimrc` 里有 `set encoding=cp936`（或 `gbk`、`euc-cn`）时，启动提示 LSP 客户端没有加载，补全、跳转和检查不能用 | 删掉这一行。Cavim 用 UTF-8，GB18030 编码的文件照样能打开，保存时编码不变 |
| 界面语言只用 `en_US.UTF-8` 完整测过 | 中文乱码时，先 `setenv LANG en_US.UTF-8`（bash：`export LANG=en_US.UTF-8`）再启动 |

## 检查

`:cvlint` 不代替 SpyGlass 和综合工具的检查。下面这些它不报：

| 问题 | 绕法 |
|---|---|
| 寄存器在异步复位分支里漏了赋值，不报 | 用 SpyGlass 检查 |
| `logic r = 0;` 又在 `always_ff` 里给 `r` 赋值，不报；VCS 会当成错误 | 初值写在复位分支里 |
| 两个 `always_ff` 调用同一个 task，task 里给同一个信号赋值，不报多驱动 | task 里不要给外面的信号赋值，或者用 SpyGlass 检查 |
| 两个普通的 `always` 写同一个 `reg`，或几个 `assign` 接同一根 `wire`，不报。语言标准允许这样写 | 新代码用 `logic`、`always_ff`、`always_comb`，这样就会报 |
| 设了 `[design].top` 时，不属于这个顶层的模块（测试平台）检查得不全，`generate` 块里的内容不查；`:cvlint` 会写明哪些模块没有查 | 给测试平台单独建一个配置，用 `:cvprojectswitch` 切过去再查；或者用 `:vcs` |
| 错误非常多时，后面的检查会略过 | 先改掉列出的错误，再检查一次 |
| 误报锁存器：`always_comb` 里只在一个 `if` 内用的临时变量 | 在块的开头给它一个默认值 |
| 时钟块里用 `=` 给临时变量赋值，也报“应当用非阻塞赋值” | 把临时变量移到 `always_comb`；或者关掉 `blocking_nonblocking_assignments` |
| 有很多循环的设计（如 LFSR），`:cvlintall` 会慢一秒左右；interface 很多的大工程（如 Vortex），改了代码以后要四五秒 | 没有绕法 |

## 重命名、跳转

重命名不能确定的地方会先列出来问你，按回车就取消，文件不变。

| 问题 | 绕法 |
|---|---|
| `begin : 名字` 这样的块标签和 modport 名不能改 | 用 `:%s` 手工改，再用 `:cvlint` 检查 |
| 类的成员只改能确定的：经几层句柄访问的（`h.q.x`）、经 `typedef` 或内层类访问的，只列出或拒绝 | 按列表手工改 |
| 模块里导入了工程以外的 package（如 `import uvm_pkg::*;`），而名字来自更外面的导入时，只列出，不改 | 按列表手工改；或者把那个 package 加进文件表 |
| SDC、Tcl、脚本里的名字不会改 | 用 `\g` 搜索旧名字，手工改 |
| 几个模块都包含的头文件里，`gd` 和 `K` 有时找不到 | 用 `gr` |
| interface 的数据类型是参数时，`gd` 找不到它后面的字段 | 用 `\g` 搜索 |
| 刚改完另一个文件就用 `gr`，结果可能还是旧的 | 等一秒再查一次 |
| 没有配置文件的工程，跨文件的功能不完整 | 用 `:cvprojectnew` 建一个 |

## 写代码和格式化

| 问题 | 绕法 |
|---|---|
| 函数、任务的实参换行后，每行一个，但不对齐 | 选中这几行，用 `ga` 手工对齐 |
| 单独一行声明会写成 `logic [W-1:0] sync_q ;`，分号前多一个空格 | 没有绕法，不影响编译 |
| 有些端口表的行尾注释没有对齐；很长的调用偶尔被折成阶梯状 | 选中后用 `ga` 手工对齐；或者用 `// verilog_format: off` 和 `// verilog_format: on` 包住这一段 |
| 大文件上 `gg=G` 很慢 | 用 `:cvformat` |
| 没有 `lazyverilog.toml` 时，打字缩进 4 格，`:cvformat` 缩进 2 格 | 用 `:cvprojectnew` 建一个配置文件 |
| 层次路径的补全，到了别的文件里的 `generate` 块就停 | 手工写这一层，后面用 `:cvlint` 检查 |
| 第一次打开一个大工程要几秒到十几秒建索引 | 每个工程一次，等它完成 |

## 连线

| 问题 | 绕法 |
|---|---|
| `:cvconnectgroup` 不接受结构体类型的端口 | 用 `:cvconnectexport` 导出，或用 `:cvconnect` 一个一个接 |
| 数组端口（`logic [7:0] d [4]`）不能成组连接或导出 | 手工写 |
| `generate` 块、实例数组里的实例，按位置连接的例化，用 `.*` 的例化，不能自动改 | 手工改，或者先改成 `.端口(信号)` 的写法 |
| 包含文件里的 `` `ifdef ``、模块里 `` `ifdef `` 之下的参数，AutoInst 写成没有条件的 | 换一种宏配置编译前，手工加上 `` `ifdef `` |
| 端口挪进没启用的 `` `ifdef `` 分支以后，`:cvupdate` 当成已删除，把它的连接注释掉 | 预览里有 `stale port` 时，先看模块里这个端口是不是还在 `` `ifdef `` 下；在的话不要应用，手工给这行连接加上 `` `ifdef `` |
| `:cvinst`、`:cvupdate` 和空例化上的 AutoInst，把带条件的端口写成没有条件的，也不提示 | 手工加上 `` `ifdef ``，再用两种宏配置各编译一次 |
| 端口名是转义名（`` \scan[0] ``）时，`:cvinst` 写成 `.scan[0] (scan[0])`，编译报语法错误 | 手工改成 `` .\scan[0] (…) ``，名字后面要留一个空格 |
| `:cvconnectgroup` 填写条件外的空连接 `.p ()` 时不看端口的条件；例化头在 `` `ifdef `` / `` `else `` 里时，新连接会写进 `` `else `` 分支 | 这样的例化手工连 |
| 例化的连接全在 `translate_off` 里时，`:cvconnectgroup`、`:cvconnectexport` 写完会多一个逗号，综合报错 | 这样的例化手工连 |
| 模块里没启用的 `` `ifdef `` 之下的参数，`:cvupdate` 把例化里给它的值当成失效的注释掉 | 预览里有 `stale parameter` 时先看模块，是这种情况就不要应用 |
| 同一个例化在 `` `ifdef `` 和 `` `else `` 两边各写了一遍时，`:cvconnectgroup`、`:cvconnectexport` 只看启用的那一边 | 另一边手工改 |
| `:cvupdate` 不处理没启用的 `` `ifdef `` 分支里的旧连接 | 打开那个宏再运行一次，或手工改 |
| 导出只到当前模块，再上一层的例化不会跟着改 | 到上一层运行 `:cvimpact`、`:cvupdate` |

## VCS、SpyGlass、Verdi

| 问题 | 绕法 |
|---|---|
| `:vcs` 只编译，没有运行仿真的命令 | 编译完会显示启动仿真的命令，复制到终端里运行 |
| 数组多驱动时，VCS 对每个元素报一条 `[ICSD]`，都指向声明的那一行 | 光标放在信号上，用 `:cvdriver` 找驱动 |
| SpyGlass 的 CDC 目标在复杂设计上可能要跑很久 | 用 `:cvstop SpyGlass` 停掉 |
| SpyGlass 对每个写了 `#DLY` 的文件报一条 `CheckDelayTimescale-ML` | 用随包的 waiver，见[使用手册](MANUAL.md)里 `dly.awl` 那一段 |
| 不能读 Xcelium 的日志 | 没有绕法 |
| 除 lint 以外的 SpyGlass 目标，结果按通用格式读，可能不完整 | 用 `:spyglasslog` 打开原始报告核对 |

## 终端、窗口和文件

| 问题 | 绕法 |
|---|---|
| `cavim` 启动后马上返回，等编辑器关闭的程序（`git commit`、`crontab -e`）以为已经写完 | 给它们用 `cavim -f`，例如 `git config --global core.editor "cavim -f"` |
| 两个 gvim 开同一个工程，跨文件的修改碰到另一个 gvim 开着的文件会先问；但两边都开着的文件不问 | 一个工程只开一个 gvim；要开两个就先都保存 |
| 在 gvim 里点右键是扩大选区，不是菜单 | 用命令，忘了名字就输入 `:cv` |
| `:cvinfo` 不显示版本 | 在终端运行 `cavim-doctor` |
| 旧版本不会自动删除，每个约 120 MB | 确定不用了，删掉 `~/.local/cavim` 下旧版本的目录，不要删 `current` 指着的那个 |
| 没有配置文件的工程，索引留在 `~/.cache/lazyverilog`，工程删了它还在 | 可以整个删掉，下次打开时重建 |

## 安全

| 问题 | 绕法 |
|---|---|
| `lazyverilog.toml` 的 `[eda]` 里写的命令和参数，在你运行 `:vcs`、`:spyglass`、`:verdi` 时执行 | 别人给的工程，先看一遍这一段再运行 |
