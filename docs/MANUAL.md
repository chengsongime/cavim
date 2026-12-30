# Cavim 使用手册

第一次用，先看[从一个已有的 RTL 工程开始](QUICKSTART.md)；在 Vim 里 `:help cavim` 有简短说明。这里是全部命令、按键和选项。项目简介和安装见源码仓库的 README（离线包见包内 `README.txt`）。

用之前看一遍[使用规则](QUICKSTART.md#使用规则)和[已知问题](KNOWN_ISSUES.md)。每一版改了什么，见[更新记录](CHANGELOG.md)。

Cavim 把 [LazyVerilog](https://github.com/lazyverilog/LazyVerilog) 的编辑器和界面功能带到 gvim（经典 Vim 9）。
语言服务是上游的 `lazyverilog-lsp`，版本 v2.3.2；离线包里的那一份另有本项目的改动。
本仓库是 Vim 侧的客户端和界面，对照上游的 Neovim 插件和 VS Code 扩展编写。

[RTL 编码规范](RTL_STYLE.md) 记录新代码的语义命名、接口分组、状态机和流水线约定。用 `:cvconnectgroup` 连接同层或跨层接口组，`:cvconnectexport` 将整组端口导出到当前模块。

## 从 lazyverilog-gvim 升级

本项目原名 lazyverilog-gvim，后来改名 Cavim。

| 项 | 旧 | 新 | 升级后 |
|---|---|---|---|
| 配置变量 | `g:lazyverilog_gvim` | `g:cavim` | 旧名仍然有效；两个都设时用 `g:cavim` |
| 配置函数 | `lazyverilog#config_set()` | `cavim#config_set()` | 旧名仍然有效 |
| gvim 外观 | `g:lazyverilog_gui` | `g:cavim_gui` | 旧名仍然有效 |
| 其他函数、高亮组 | `lazyverilog#…`、`LazyVerilog…` | `cavim#…`、`Cavim…` | 自己的 vimrc 里用到的要改名 |
| 收藏、lint 基线 | `~/.local/share/lazyverilog-gvim/` | `~/.local/share/cavim/` | 新位置没有时读旧文件，旧文件不动 |
| 撤销历史 | `~/.cache/lazyverilog/undo` | `~/.cache/cavim/undo` | 旧历史仍可读 |
| 离线包安装目录 | `~/.local/lazyverilog` | `~/.local/cavim` | `install.sh` 把 `~/bin` 里同名的旧链接接过来；其余旧链接和旧目录用它自己的 `uninstall.sh` 删除 |
| 测试环境变量 | `LAZYVERILOG_*` | `CAVIM_*` | 要改名 |

换了前缀、旧写法不再有效的（自己的 vimrc 映射、脚本、模板里用到时要改）：

| 旧 | 新 |
|---|---|
| `:lvinfo`、`:lvwave` 等 `:lv…` / `:Lv…` 命令 | `:cvinfo`、`:cvwave` 等 `:cv…` / `:Cv…` |
| `lvim`、`lgvim`、`lvimdiff`、`lgvimdiff`、`lview` | 只有 `cavim`，打开 gvim；比较用 `cavim -d 旧 新`，只读用 `cavim -R 文件` |
| `lv-doctor`、`lv-selftest`、`lv-format-check` | `cavim-doctor`、`cavim-selftest`、`cavim-format-check` |
| 个人片段和模板里的 `$LV_DATE`、`$LV_AUTHOR` 等变量 | `$CV_DATE`、`$CV_AUTHOR` 等 |
| `LV_VIM`、`LV_CORPUS_PARSE` 等环境变量 | `CV_VIM`、`CV_CORPUS_PARSE` 等 |
| `:lvupdate` 写进 RTL 的 `LV stale` 注释 | `CV stale`（已有的注释不改） |

离线包里的服务端工具也可用 `cavim-lsp`、`cavim-fmt`、`cavim-lint`、`cavim-rtltree` 调用。不变的只有属于上游的
`lazyverilog-*` 原程序名、服务端协议里的命令名，以及工程里的 `.cache/lazyverilog/`。

新旧两份插件不要同时装，启动时会提示旧的那份在哪里。

### 工程配置文件改名

工程的配置文件现在叫 `cavim.toml`，以前叫 `lazyverilog.toml`。内容和写法没有变。

- 已有的 `lazyverilog.toml` 照样读，不改名也能用。`:cvinfo` 里会写明用的是旧名字。
- 要改名，打开这个工程的任意文件，运行 `:cvprojectnew`，确认即可；自己用 `mv` 或 `git mv` 改也一样。
- 同一个目录里两个都有时，只读 `cavim.toml`。
- 改名以后，旧版本的 Cavim 和 Neovim 版 LazyVerilog 找不到这个文件。还有同事用旧版本时，先不要改。

## 和自己的 Vim 插件一起用

`cavim` 照常读 `~/.vimrc` 和 `~/.vim`。那里的插件和 Cavim 要同一样东西时，只在 Verilog/SystemVerilog 文件里这样处理，其他文件不变：

| 你装的 | 在 RTL 文件里 |
|---|---|
| 把 `.v`、`.sv` 设成别的文件类型的（如 `verilog_systemverilog.vim`） | 类型改回 `verilog` / `systemverilog`，否则补全、检查、跳转都不会启动 |
| 另一份 `yegappan/lsp` | 不用它，用随包的那份（带 Cavim 需要的修改） |
| `vim-lsp` | 可以同时装；重名的几个命令（如 `:LspHover`）是 Cavim 的 |
| 自动弹补全菜单的：coc.nvim、asyncomplete、AutoComplPop、MUcomplete、neocomplcache、neocomplete、vim-auto-popmenu | 关掉，只留一个菜单 |
| 自动检查的：ALE、Syntastic | 关掉，检查由 Cavim 做 |
| 自动补括号的：auto-pairs、delimitMate | 照常用，只是不再配对 `'` 和 `` ` ``（`8'hff`、`` `define `` 里它们是单个的） |
| 映射了回车、`<Tab>` 的：vim-endwise、Supertab、SnipMate 等 | 照常用。菜单里选中了一项时回车是确认；刚展开的代码片段或例化还有空要填时，`<Tab>` 先跳到下一处 |
| vim-gitgutter | 用你的，随包的 vim-signify 不启动 |
| UltiSnips、YouCompleteMe | 用不了：随包的 Vim 没有 Python。启动时不再弹提示 |

`:cvinfo` 的 `plugins` 行和 `cavim-doctor` 列出找到了哪些、怎么处理的。

- 不要 Cavim 动它们：`let g:cavim = {'quiet_others': 0}`。文件类型仍然会改回来。
- 只想留某一个：在 `~/.vimrc` 里给缓冲区设好它自己的开关，Cavim 不改已有的值，如 `autocmd FileType verilog,systemverilog let b:ale_enabled = 1`。
- 怀疑问题是自己的插件引起的：`cavim --alone top.sv` 不读 `~/.vimrc` 和 `~/.vim`。这样启动后正常，就是其中某个插件的原因。

## 命令改名（2026-12-24）

命令名统一成 `cv` + 对象 + 变体，同一对象的命令按 `<Tab>` 时排在一起；调用外部工具的命令用工具名。
旧名字仍然可用，写在 vimrc 映射里的不用改，但不再列出：输入旧名字的开头按 `<Tab>`，补全成新名字。
你自己的插件或 vimrc 里有同名的命令（如 `automatic-verilog` 的 `:RtlTree`）时，旧名字归它，这里的用新名字。

| 旧 | 新 |
|---|---|
| `:rtltree`、`:rtltreeelab`、`:rtltreereverse` | `:cvtree`、`:cvtreeelab`、`:cvtreereverse` |
| `:connect`、`:connectgroup` | `:cvconnect`、`:cvconnectgroup` |
| `:exportgroup` | `:cvconnectexport` |
| `:cvcheckgroup` | `:cvconnectcheck` |
| `:connectundo` | `:cvundo` |
| `:lint`、`:lintall`、`:lintchanged`、`:lintbaseline`、`:lintnew`、`:lintreport` | 前面加 `cv`：`:cvlint`、`:cvlintall` 等 |
| `:format`、`:inst`、`:interface` | `:cvformat`、`:cvinst`、`:cvinterface` |
| `:cvprofile` | `:cvprojectswitch` |
| `:cvtoml` | `:cvprojectnew` |
| `:cvrescan` | `:cvprojectrescan` |
| `:cvreg` | `:cvconereg` |
| `:cvfavs` | `:cvfavlist` |
| `:spyglassreport` | `:spyglasslog` |

## 已实现

- 语言服务：经 `yegappan/lsp` 接入 `lazyverilog-lsp`，提供诊断、补全、跳转定义、引用、重命名、
  hover、签名帮助、文档符号、工作区符号、代码动作、inlay hints、折叠范围。
  服务端异常退出后，打开或重新读入（`:e!`）任一 Verilog 文件就会重新启动，已打开的 `.v`、`.sv` 文件全部重新接上，`:LspServer restart` 也一样。
- `:cvformat`：整文件或选区格式化，调用服务端 `lazyverilog.format`。保存时经
  `textDocument/willSaveWaitUntil` 按 `cavim.toml` 的 `enable_format_on_save` 自动格式化。
  没有格式化时会说明原因：服务端拒绝时给出行号（如第 3 行字符串没有结束引号），缓冲区不可修改，
  或缓冲区还没有文件名（先保存）。保存时服务端拒绝格式化、3 秒内没有回答，或按下 `<C-C>`，
  文件都按原样写盘（不做格式化和 AutoArg）并提示。
  注释掉的代码默认不动；在 `[format]` 里写 `align_commented_code = true` 后，独占一行的
  `//input logic scan_en,`、`//assign a = b;`、`//.en(en),` 这类代码按旁边未注释的代码对齐，只改 `//` 后面的空格。
  普通说明文字、`/* */` 里的内容、按格式要拆成两行的语句（如 `//if (a) b <= c;`）保持原样。
- `:cvlint` / `:cvlintall`：结果进 quickfix（标题 `Cavim Lint` / `LintAll`，`[类别]` 前缀，底部打开），`<CR>`、`:cn` 跳转。
  在 quickfix、层次树或预览窗口里执行时，检查的是最近用过的 RTL 窗口里的文件。
- `:cvtreeelab`：从顶层文件查看参数展开后的硬件实例，保留 generate 作用域和数组下标。
- `:cvdriver`、`:cvload`、`:cvtrace`、`:cvcone`、`:cvconereg`：沿实例端口、赋值和位选追踪信号，可跳转到源码。
- `:cvtree [align|noalign]` / `:cvtreereverse`：模块层次树，支持对齐、路径模式、折叠、跳转。
- `:cvinterface [inst]` 与 `:cvinterface <inst1> <inst2>`：接口连线和单实例连线表。
  表内 `C` 接线、`D` 断开。
- `:cvconnect <module1> <module2>`：按模块选择实例和端口，或直接指定完整路径。索引完整且只有一个匹配实例时跳过实例选择。
- `:cvautowire`：预览并应用缺失的声明。写不了的信号列在 `Failed to add:` 下并注明原因。只看光标所在的模块，光标不在任何模块里时会说明。
- `:cvaction`：代码动作菜单，覆盖 AutoInst、AutoArg、AutoFunc（光标放在函数或任务名上）、AutoFF、AutoFF All、
  快速修复和模板片段。此处用不了的动作带 `(unavailable: 原因)`，选中不改文件。
  `Insert always_ff block`、`Insert always_comb block` 插在光标行上方；光标在另一个块或例化里面（包括它的 `end`）时插到它后面。
- `` `ifdef ``：服务端只按工程的宏定义解析（`cavim.toml` 的 `[design] define = [...]` 或
  filelist 的 `+define+`），未定义宏下的端口、连线对它不可见。代码动作若会删掉 `` `ifdef``/`` `endif``
  行会先确认，默认取消。打字缩进把条件编译行放第 0 列，与 `:cvformat` 一致。
- `:cvmacro` 显示当前宏调用和条件分支，`:cvmacrodef` 跳转到生效的定义。灰显采用服务端 slang 的预处理结果。
- 打字缩进（回车、`=`、`gg=G`）的模块体缩进跟工程 `cavim.toml` 的
  `[format] default_indent_level_inside_outmost_block` 一致（随包模板为 0，模块体从第 0 列开始；
  没有 toml 时缩一级）。每级空格数（'shiftwidth'、'softtabstop'）取 `[format] indent_size`；自己在 `~/.vimrc` 或
  文件的 modeline 里设过时以自己的为准。自己设 `b:systemverilog_indent_modules` 时以自己的为准。
  其余按 `:cvformat` 的层次：跨行语句的续行只缩一级，语句结束后回到它开始的那一层；端口表里的注释不改变层次；
  多行的 case 标号同级；`end_addr`、`begin_ptr`、`join_t` 这类名字不会被当成关键字拉到左边。
  仍与 `:cvformat` 不同的是按括号后第一个字符对齐的长列表，`gg=G` 只缩一级。
- 附带插件（离线包）：easy-align、vim-mark、signify、surround/repeat、vim-vsnip 代码模板、
  fzf + ripgrep，以及 Vim 内置 matchit/comment/cfilter/editorconfig。清单、按键和改过的问题见 `docs/EXTRAS.md`。
- 格式对齐：由服务端格式器负责，配置项见 `testdata/format/cavim.toml` 和上游
  `lazyverilog.toml` 的 `[format.*]` 段（端口、变量、语句、例化、枚举、modport 对齐）。
- 折行（随包模板，100 列）：超长的表达式先在运算符处换行（宏也算操作数），函数调用尽量保持完整，
  单独一行仍放不下才按参数折行；拼接里有放不下的调用时，先每个元素一行。只有名字的长拼接
  `{a, b, c}` 写在一行就留在一行，不会折开；
  行尾带 `// spyglass disable`、`// verilog_lint: waive`、`// nolint` 等豁免注释的行不折行，豁免的仍是那一行；分行写的断言、`property`、`coverpoint ... iff` 和敏感列表、条件一样，
  合并后超过 100 列就保留原来的分行；case 标签后另起一行的语句也一样。`for` 头不会在 `i = i + 1` 中间断开。
- 每行一个名字的 `localparam IDLE = 0,` 列表保留分行，`=` 对齐；参数、端口后面的 `//` 注释原来在同一列的，
  格式化后仍在同一列。逗号全部写在行首的端口表、连接表，只要有一个逗号必须留在行首（前面是 `//` 注释或
  `` `ifdef``），就全部留在行首。
- 宏：与宏相连的字（``data`SUF``、`` `P(x)_q``）保持相连，`` a - `NEG`` 中间的空格保留。宏参数里分行写的
  语句（`` `DV_SPINWAIT(do begin ... end while (...);)``）保持原样，只随宏一起缩进。例化末尾
  `.q(x)); // 注释`，前面的端口也各有注释时，注释留在该端口那一行。

## 目录结构

```
plugin/cavim.vim            命令、autocmd、启动注册
autoload/cavim.vim          配置、setup、:cvformat、保存钩子
autoload/cavim/commands.vim 命令清单（`:cv` 菜单、补全、旧名字）
autoload/cavim/lsp.vim      LSP 请求、WorkspaceEdit、UTF-16 列换算
autoload/cavim/ui.vim       临时缓冲区、预览、选择器、高亮
autoload/cavim/tree.vim     RtlTree
autoload/cavim/interface.vim Interface
autoload/cavim/group.vim    ConnectGroup
autoload/cavim/connect.vim  Connect
autoload/cavim/lint.vim     Lint / LintAll
autoload/cavim/codeaction.vim 代码动作、AutoWire、AutoFF
ftdetect/cavim.vim          *.sv/*.svh -> systemverilog，*.v/*.vh/*.vi/*.vinc/*.vlib -> verilog
autoload/cavim/ftdetect.vim 内容是 Verilog 的 *.h -> verilog
autoload/cavim/others.vim   和 ~/.vim 里别的插件共存：文件类型、补全菜单、回车和 Tab
autoload/cavim/extras.vim   附带插件的加载、设置、按键、片段展开、新文件模板
after/ indent/                    内置 Verilog/SV 语法、matchit、缩进的修复（见 docs/EXTRAS.md）
snippets/ templates/              代码模板库、新文件模板
etc/ripgreprc                     :Files / :Rg 的默认排除项
scripts/extras/                   附带插件的版本锁定（pins.sh）和补丁
scripts/fetch-extras.sh           取回附带插件到 build/extras（测试和打包都用）
tests/                            无头 Vim 测试（每个 test_*.vim 一个 Vim 进程）
testdata/                         测试夹具（离线包里是 testdata.tar.gz），每个目录自带 cavim.toml 与 .f
scripts/install.sh                依赖安装脚本
scripts/run-tests.sh              测试入口（CV_VIM / CAVIM_LSP 可指定 vim 与服务端）
scripts/el7/                      CentOS 7 离线包：devel rpm 清单、Vim 编译、打包、包内启动器
```

## 内网离线包（CentOS / RHEL 7）

离线包自带 Vim 9.2（GTK2）、yegappan/lsp、本插件、
lazyverilog-lsp/fmt/lint/rtltree 和 glibc 2.28。在无 root、无网络的
CentOS 7 上解压后运行 `./install.sh`，新开终端即可使用（命令目录会写进 `~/.bashrc`、`~/.cshrc`，`--no-path` 不写）。其余安装说明见包内的 `README.txt`。

在自己的代码上启用 `:cvformat` 之前，可以先用 `cavim-format-check` 在副本上试一遍
（从源码安装的用 `scripts/check-format-corpus.sh`，参数相同）：

```sh
cavim-format-check ~/proj/rtl /tmp/fmtcheck ~/proj/cavim.toml   # 第 3 个参数可省，用树里自己的 toml
less /tmp/fmtcheck/summary.txt          # 汇总；逐个问题在 report.txt，原件、格式化后的副本在 orig/ formatted/
diff -r /tmp/fmtcheck/orig /tmp/fmtcheck/formatted | less
```

源目录只读不写（前后校验和必须一致，符号链接按其指向的文件复制；指向不存在文件的链接若是源文件则停止，其他的跳过并在 report.txt 中列为 `DANGLING`）；工作目录必须是新目录，
不能在源目录里面或包含它。逐文件检查：去掉空白后的文本不变、记号序列不变（标识符、
字符串、转义标识符、`//` 注释、`` `define `` 行）、再格式化一次不变、格式化器无报错；
另统计格式化后新出现超过 `column_limit`（默认 100）列的文件，仅供参考。退出码 0 全部通过，
1 有检查失败，2 参数或环境错误（什么都没格式化）。

局限：这是"只动空白"的文本级检查，不理解语义。缩进、对齐、换行位置是否合乎习惯要自己看
`diff`；宏展开后的结果、`` `ifdef `` 未选中分支里的代码只按文本比较；设 `CV_CORPUS_PARSE`
（一条以文件名为最后参数、对单个文件可用的解析或 lint 命令）可以再比较格式化前后能否解析，
对依赖 include 或包的文件不适用。

离线包的默认 Vim 配置在系统 vimrc（`$VIM/vimrc`，源文件
`scripts/el7/bundle/system-vimrc`）和 `$VIM/gvimrc`（`system-gvimrc`）里：4 空格缩进、
行号、独立标记列、当前行、TAB/行尾空格可见、不折行、持久撤销
（`~/.cache/cavim/undo`）、GBK 兼容、鼠标、搜索高亮、状态栏 `[E:n W:n]`（选了 `[profile.NAME]` 时前面还有 `[NAME]`）
（一个文件超过 200 条诊断时先显示错误和编译器的消息，末尾的 `+n` 是没有显示的条数，`:cvlint` 列出全部）、
retrobox 暗色；gvim 用 JetBrains Mono 11（随包装到 `~/.fonts/cavim`，找不到时
DejaVu Sans Mono 11）、中文文泉驿等宽微米黑、去掉工具栏、命令行里确认、48×150。
系统 vimrc 在 `~/.vimrc` 之前读，所有设置都可在 `~/.vimrc` 里改；gvim 的字体、
大小、工具栏来自 `g:cavim_gui`，在 `~/.vimrc` 里改它的键，或
`let g:cavim_gui = {}` 保持 gvim 自己的默认；`~/.vimrc` 里设了 `guifont` 时保留。

## 使用

`.sv`/`.svh`/`.v`/`.vh`/`.vlib` 打开即连上服务端，头文件扩展名 `.vi`、`.vinc` 也按 Verilog 打开，用法同 `.vh`。工程里的 `.h`（如 OpenC910 的 `cpu_cfig.h`，只有宏定义）按内容判断：跳过开头的注释和空行（最多看 300 行），第一行代码是编译指令（`` `define ``、`` `ifdef ``、`` `include `` 等）、带值的 `parameter`/`localparam`、带 `[范围]` 的端口或线网声明、`assign` 或 `module` 头时，按 Verilog 打开，用法同 `.vh`。这些写法在 C 里都不合法，所以 C/C++ 头文件（第一行是 `#ifndef`、`#pragma`、`typedef` 等）不受影响。判断不对时用 `:set filetype=verilog` 或 `:set filetype=c` 改。`*.f`、`*.vf` 是空文件，或第一行内容是选项（`+incdir+`、`-f`）、Verilog 文件名、`//`/`#` 注释时，按文件表打开（`filetype=filelist`），不再当成 Fortran。

安装包自带的 vimrc 开了 `ignorecase`，只用于搜索。`:s` 和 `:g` 区分大小写，`:s/req_/snp_/g` 不会改到 `U_REQ_BUF`；要忽略大小写就在模式里写 `\c`。

命令：命令名都用小写输入，`<Tab>`/`<S-Tab>` 补全命令名和参数（多个候选时命令行上方弹出列表，候选多于屏幕行数时列表随选择滚动；文件参数里可用 `$变量` 和 `\ `），可带范围（`:'<,'>cvformat`、`:1,3cvformat`），历史里保留小写。按大写输入（`:CvFormat`）同样可用。Vim 规定用户命令必须大写开头，所以插件在 `:` 命令行里接管 `<Tab>`/`<S-Tab>`/`<CR>`（小键盘回车、`Ctrl-J` 和 `q:` 窗口里的回车同样有效），只处理本插件的命令，其他命令和搜索照常；`lowercase_commands = 0` 关闭，vimrc 里已映射命令行 `<Tab>`/`<CR>` 时不覆盖（`:cvinfo` 里会提示）。

| 命令 | 作用 |
|---|---|
| `:cv` | 按对象分组列出全部命令，每条带说明，建工程配置的命令在最前面。输入文字过滤（命令名或说明里的字都行），回车执行；必须带参数的命令会写到命令行上，等你补完参数。先选中几行再用时，选区交给能处理选区的命令。`LANG=C` 下只列命令和参数 |
| `:cvformat` / `:'<,'>cvformat` | 格式化整文件 / 选区 |
| `:cvlintchanged [files/lines]` | 按 Git 改动文件（默认）或新增、修改的行筛选 |
| `:cvlintbaseline` | 保存当前工程和配置的完整诊断，覆盖前确认 |
| `:cvlintnew [new/existing/resolved/all]` | 与基线比较，默认仅列新增，也可看存量、已解决项或全部差异 |
| `:cvlintreport` | 恢复最近一次增量检查的完整当前报告，不重新编译 |
| `:cvlint` / `:cvlintall` | 当前文件 / 当前文件所在工程的 lint 结果（quickfix），按当前文本完整计算（语法、规则，以及展开整个设计才能发现的未声明名字、位宽、端口不匹配、缺少的模块），不等后台编译，后台编译关着时也一样。没有查到的部分在消息里说明原因：没有文件表、文件表里有文件不存在、`[design].top` 写错或没设而略去的几条、`[design].top` 之外的模块（如测试平台）里没有展开的 generate 块、只由这些模块例化的模块里没有查的重复驱动等。`:cvlintall` 只报这样的模块有几个；在那个文件里运行 `:cvlint` 就写明是哪个模块、哪一部分没有查（不止一个时只写前两个名字）；什么都没查时说 `nothing was checked`。启动后或修改后的第一次要展开整个设计，大工程要几秒，这时显示提示。在树窗口、quickfix 等不是 RTL 的窗口里运行时，检查最近用过的 RTL 窗口里的文件，没有这样的窗口时拒绝。`:cvlint` 对本文件 include 进来的文件只报条数，`:cvlintall` 列出。toml 有语法错误时不检查，直接报错误位置。源文件超过 `lint_all_confirm_files` 个时 LintAll 先确认。列表按重要性分三段：错误，可能影响功能的警告（编译器报的位宽、符号、连接，以及锁存器、缺 `default` 等规则），代码风格；每段内按文件和行号。文件里有语法错误且错误超过 20 条时，第一条语法错误排在列表最前并注明还有几条，该文件其余的错误可能由它引起，归为 `follow-on` 类放在列表最后（按 `f` 可单独看），一条不少。编译器的警告末尾带规则名，如 `[width-trunc]`；工程里不想看的，把名字写进 `cavim.toml` 的 `[lint] nowarn = ["width-trunc"]`，保存后 lint 列表和文中标记都不再出现（也可写规则名如 `lint-style`、组名如 `conversion`、错误名如 `MissingTimeScale`，由命令行 `lazyverilog-lint` 列出；写错名字时有提示）。超过 1000 条时消息里先说有几条错误（按 `e` 只看错误），再列出各类别的条数（按 `f` 只看一类）。列表先显示前 3000 条，其余在空闲时补齐（二十万条约 2 秒） |
| `:cvtree [align\|noalign]` | 正向模块层次树；在实例行按 `Y` 复制实例路径（如 `top.u_core.u_a`）。生成循环或实例数组里的一行对应多个实例，`Y`、`K` 会让你选一个，路径带生成块名和下标。`r` 刷新，工程文件被 git 等别的程序改过也会重新读取 |
| `:cvtreeelab [align\|noalign]` | 按当前文件第一个模块展开硬件层次。只显示有效分支，`Y` 复制完整路径，回车跳转后 `:cvpath` 和 `:cvfav` 沿用该路径，`r` 重新展开。建议从设计顶层运行 |
| `:cvproject [配置 [配置]]` | 查看工程配置的 top、嵌套文件表、宏和 include 及其来源、缺失项（“Check”是要处理的问题，“Notes (no errors)”只是说明，工具报错时才需要看）；给两个名字时比较差异。用 `:pclose` 或在窗口里按 `q` 关闭 |
| `:cvprojectadd [文件]` | 把当前文件（或指定文件）写进所选配置的文件表：排在同目录最后一个文件后面，写法跟随那一行（`$RTL/a.sv`、相对路径）；`_pkg` 文件排在同目录的普通文件之前。新目录的第一个文件排在上一级目录的文件前面，写成和其他行一样的相对路径。文件在嵌套的 `-f` 表里时加到那一个表。文件还没有存到磁盘上时不加，先保存（所在目录不存在时先建目录）。路径里有空格时写在双引号里；这样的路径 VCS 能读，SpyGlass 和 Verdi（2022.06）读不了，最好改名。`:cvlint` 提示 `this file is not in the filelist` 时用它，随后改动立即生效 |
| `:cvprojectswitch [配置]` | 切换仿真、综合等工程配置，见下文“工程配置切换” |
| `:cvupdate [模块名]` | 从影响报告选择要更新的例化，预览新增端口、失效映射和可选输出线网，应用后刷新报告 |
| `:cvimpact[!] [模块名]` | 按完整实例路径检查接口变化和连接问题。省略模块名时使用光标所在模块。`!` 在内存中记录比较基线。没有任何例化被展开时，标题写 `N not elaborated` 和原因（生成分支关闭、不在顶层之下等），列表给出源码中的位置。写了 `[design].top` 时，不在它之下的例化不检查，标题末尾写出个数和第一处位置。标题带 `[partial]` 表示有错误可能隐藏例化，或就在例化所在的模块里；无关文件里的错误不算 |
| `:cvwidth [完整实例路径]` | 查看光标处实例的参数默认值、覆盖、求值结果、端口与实参的类型、符号性和转换前位宽。字符串参数显示原文，超过 32 位的值用十六进制完整显示，接口端口显示接口、modport 和所连实例。可指定 `:cvwidth CHIP_TOP.U_CORE.U_FIFO`。生成块里的实例列出展开后的全部路径供选择；光标在实例上、各路径的参数、位宽和连接都相同时（例如两个相同的 Die）不询问，直接显示第一个，并注明还有几个相同的。设了 `[design] top` 时和 `:cvpath` 一样只列该顶层下的；光标处的实例没有展开时（条件不成立的分支）说明这一点，不显示外层模块。未知值显示 `? (unresolved)` 并保留原式。参数和端口按列对齐：方向、名字、类型、位宽、连接的表达式及其位宽，取默认值的参数注明 `(default)`。行数多于窗口时标题写出总行数，用 `Ctrl-F`、`Ctrl-B` 翻页（和 `K` 的悬浮窗相同），`Esc` 关闭 |
| `:cvmacro` | 光标放在宏名上，查看调用点的展开结果、定义和来源。放在条件编译块内可查看各层生效条件 |
| `:cvmacrodef` | 跳到调用点实际使用的定义，支持源文件、嵌套头文件、TOML 及文件表。`Ctrl-O` 返回 |
| `:cvdriver [信号]` / `:cvload [信号]` | 只看直接驱动 / 直接负载。省略信号时使用光标处的信号：生成块里的信号会问是哪一个，结构体成员按成员取，`.port(...)` 的端口名就是子模块的端口；光标所在的生成分支在所选实例里不存在时，说明是哪个分支。可传 `result_data`、`req.data` 或 `CHIP_TOP.result_data[5]` |
| `:cvtrace [信号]` | 同时列出直接驱动和负载。`IN` 指向上游，`OUT` 指向下游，数字表示距离 |
| `:cvcone [信号]` / `:cvconereg [信号]` | 沿组合路径向两侧追踪，遇到寄存器或锁存器停止。`:cvconereg` 只显示这些边界。路径很长时，所查信号那一层以下的名字省去共同的前缀，标题写 `names below …, others in full` |
| `:cvtreereverse [align\|noalign]` | 反向层次树 |
| `:cvinterface [inst]` | 单实例连线表。`<Tab>` 补全当前模块里的实例名，不写时用光标所在的实例。没有端口的接口实例不开表，提示列出接在它上面的端口 |
| `:cvinterface <inst1> <inst2>` | 两实例连线表：`D` 断开光标所在行；`C` 先在第一个实例端口所在行按一次，再到第二个实例端口所在行按一次，只问线名（默认给出驱动端端口名），`Esc` 放弃。参数不列为端口行，在表下单列。一个文件有多个模块时用光标所在模块里的实例（光标所在模块没有而文件中只有一个模块同时有这两个实例时用那个模块），表头写明模块名。两个实例的每个端口都有一行，`big[7:0]`、`a \| b` 这类表达式和按位置连接的端口显示实际连接。两边按线网和位段比较，不看写法：同一线网的两种写法在一行，中间写 `x = x[0]`（`x` 只有 1 位时），只有一部分相同的写 `bus[7:0] ~ bus[3:0]`、`arr_if ~ arr_if[i]`、`st ~ st.lo`（结构体和它的成员）；确定不重叠的位段分两行，参数等未知的位段只有写法相同才算同一条。类型列照源码写宏名，接口端口写接口名、modport 和数组维度。`C` 和 `D` 不处理接口端口（要连接口实例，也不能悬空），直接说明原因；在 `~` 行按 `D` 先选断开哪一边。`C` 声明的线用驱动端展开后的类型：能用父模块参数写出的保留参数（`[DATA_W-1:0]`），否则写实际范围，导入的类型写成 `pkg::name`；两端位宽或类型不同时先问，默认取消。`D` 之后信号还有别的用处（同一行的其他连接、`.*`、关闭的 `` `ifdef `` 分支都算）时先列出来，声明保留 |
| `:cvconnect <m1> <m2>` | 跨层次连线。端口菜单每行显示方向、实例实际位宽和当前连接（`unconnected`、`tied`、`connected`），目标输入中未连接且位宽匹配的排在前面，位宽不同标 `WIDTH`。只有选 `+ New port` 才新建端口，名字按源端口给出，回车即用。两端实例的时钟接的是不同线网时，预览写 `! clock spi_clk -> pclk: another clock domain`，目标是同步器时不写。各处输入的名字不合法、是关键字、或在该模块里已作他用（实例、参数、信号、方向相反的端口）时说明原因并重新询问，不改接口。线名和各层穿透端口名按工程命名推荐（取实例名去掉 `u_`/`U_`、端口去掉 `i_`/`o_`，前缀跟随该模块已有端口和线网，不叠加），只在重名时询问。菜单和预览中选 `< Back`/按 `b` 回到上一步，已选的保留。预览按文件分组，显示完整路径、真实行号、每个文件的保存状态和改动模块的全部实例；`y` 应用，`e` 改线名和穿透端口名（保留已填的），`d` 在摘要和实际差异之间切换，`n`/`Esc` 取消。源输出已有连接时保留并分接，改接输入要单独确认。两端位宽或类型冲突、端口位宽未知，或沿用的线网、已有穿透端口比信号窄时默认取消。新线和新端口写源端展开后的类型：能用所在模块自己的参数写出且处处成立的保留参数（`[DATA_W-1:0]`，端口只用参数列表中的），否则写实际范围，导入的类型写成 `pkg::name`，非压缩维写在名字后面；`.v` 文件里写 `wire` 或不写类型。工程展开不了、而类型用到只有子模块才有的名字时停止。线声明在第一个用到它的例化之前，不会落进 `` `ifdef `` 分支。改接一个已有的穿透输入端口时，预览和确认里列出该端口在模块内的其他负载。同一模块的两个实例互连（core 0 到 core 1）时，该模块得到名字不同的一个输出和一个输入（重名时加 `_in`/`_out`）。按位置连接的实例、由宏写出的连接不改，提示原因 |
| `:cvconnect CHIP_TOP.U_CORE.out_data CHIP_TOP.U_UART.in_data` | 用完整路径指定已有输出和输入，也可以从光标所在模块写起（`:cvconnect U_CORE.out_data U_UART.in_data`）（Demo 中这两端已连好，可在副本中先断开接收端练习），也可一端写模块名。路径或方向错误时停止。两端所在的模块本身位于 generate 或数组里也可以（如 `top.g_cores[0].core.u_a.o_x` 到 `top.g_cores[0].core.u_b.i_x`，也可写模块名）：改的是共同父模块的源码，它的所有实例都得到这条连线，预览写明实例数。共同父模块到任一端之间有 generate 块或实例数组时不能连，说明原因；菜单只列能与另一端连接的实例，标题写明有几个不能连。同名的普通实例和 generate 内实例并存时改普通实例 |
| `:cvconnect [目标]` | 光标放在例化的 `.out_data(result_data)` 上，以该输出为源。目标可以是模块名或完整路径，省略时询问。多个父实例或搜索不完整时仍需选择实例。没有展开的分支按原因列出，每个原因说一次并给出处数；递归例化自身的模块（如 `popcount`）只在要找的实例可能在其下时才算。设了 `[design] top` 时只列该顶层下的实例，只有一个就不再询问；其他顶层下的用完整路径指定，另一端在同一顶层下找。有多个顶层时只列与另一端同一顶层的实例，两端没有共同顶层时不弹菜单，直接说明 |
| `:cvconnectcheck U_DMA.axi_mst U_DDR.axi_slv` | 只读核对两组的角色、方向、类型、位宽、缺失字段和时钟，支持跨层路径，`q` 关闭。写组前缀，也可以写端口全名（接口端口 `U_A.bus_out_if`、`U_A.o`），两端可以一端全名一端前缀 |
| `:cvconnectgroup U_ISP.out U_DMA.in isp` | 同层两个实例按组连线。也可在 `:cvinterface U_ISP U_DMA` 双实例表按 `gC` 选择两组并输入线名前缀 |
| `:cvconnectexport U_ISP_CORE.out isp` | 将下级实例的 `out_` 组导出到当前模块，端口名改用 `isp_` 前缀，保留实际方向。`:cvinst` 写下、别处没有声明也没有使用的同名连接（`.req_v (req_v)`）按未连接处理，换成新端口名。端口上已经先写好新名字、还没有声明时（`.sent_cnt (perf_sent)` 上用 `:cvconnectexport U_MON.sent_cnt perf_sent`），只补端口声明；这个名字在文件里别处还用到时仍算冲突。只导出一个端口时写端口全名：`:cvconnectexport U_RX.err_cnt rx_err`，省略第二个参数则沿用原名；有同名前缀的组时仍按组处理。`<Tab>` 先列组，再列不属于任何组的端口。结构体、枚举等包内类型写成 `pkg::name`；类型只在子模块内声明的端口不能导出，预览说明原因。filelist 中有文件不在磁盘上时，只要两端模块完整就照常进行，预览写明缺几个文件和第一个文件名。新端口和新连接接在最后一个后面（表里有 `` `ifdef `` 或宏时放在最前），写法跟着旁边的行：`logic` 或 `wire`、缩进、对齐、`( net )` 里的空格 |
| `:cvconnectgroup U_ISP.U_SRC.out U_DMA.U_DST.in isp` | 在两侧逐层补端口和具名映射，只在最近共同父模块声明连线 |
| `:cvundo` | 撤销最近一次 Connect、ConnectGroup、ConnectExport、CvUpdate 或重命名改动的所有文件（`u` 只撤销当前文件）；已经用 `u` 恢复的文件跳过；任一文件在那之后另有改动（缓冲区或磁盘）就整次不撤销并列出原因；用户在 Connect 前未保存的修改保留 |
| `:cvautowire` | 预览相关实例端口，补全缺失声明并保留 signed。树跳转后使用该实例上下文，直接打开文件时按当前模块默认参数展开 |
| `:cvaction` | 代码动作菜单（弹出菜单：`j`/`k`、上下键移动，输入文字过滤，数字直接选（十项以上时：输入 `12` 选第 12 项；`1` 后面还可能有数字，先移到第 1 项，回车选定），回车选择，`Esc` 取消；鼠标单击移到一项，双击或再单击它一次就选定，点菜单外面取消；滚轮、`PageDown`/`PageUp`、`Ctrl-D`/`Ctrl-U` 翻看，一屏放不下时底部提示行显示 `1-36 of 54`。所有选择菜单都这样操作） |
| `:vcs [参数]` | 后台跑 VCS 编译 + `+lint=all,noNS`（`@(posedge clk);` 这类空语句不报），结果进 quickfix，error 在最前。编译成功时消息里给出启动仿真的命令，设了 `run_dir` 时先 `cd` 到那里，路径从 Vim 的当前目录算起。参数里写 `-top 模块` 时用它代替 `[eda]` 或 profile 的顶层，不必改 toml，结果里写出实际的顶层（要两个顶层就写两次）。没有给顶层而展开出错、`[design]` 又设了 `top` 时，消息提示在 `[eda]` 里写 `top` |
| `:vcslog [文件]` | 把已有的 VCS 日志（自己的脚本跑出来的也行）读进 quickfix。相对路径依次按 `run_dir`、工程根、当前目录、日志所在目录和它的上一级去找 |
| `:spyglass [goal]` | 后台跑 SpyGlass（默认 `lint/lint_rtl`），结果进 quickfix；goal 可 `<Tab>` 补全。工程根目录下的 `*.sgdc`（时钟和约束）和 `*.awl`（豁免）自动读入。跑 `cdc/…`、`rdc/…` 而没有 `.sgdc` 时，按顶层端口名起草一份时钟和复位并预览，确认后写到 `<top>.sgdc`，核对时钟域再跑。同一信号各位的同一条消息合成一条（`prdata[0..19]`），`p` 可看每一位的原文。选中的 profile 以 testbench 为顶层时，先问是否改查 `[design]` 的顶层；两个顶层都是 testbench 时，提示切换到以设计为顶层的 profile。源码有语法错误时 SpyGlass 不检查任何规则，列表第一条说明这一点 |
| `:spyglasslog [rpt或目录]` | 读已有的 `moresimple.rpt` |
| `:verdi [参数]` | 启动 Verdi 并定位到光标处；已启动则只定位（`<leader>vd`） |
| `:cvwave [信号或完整路径]` | 将光标信号（在 `.port(...)` 的端口名上时是那个实例的端口）、指定信号或 `TOP.U_A.data[3]` 加到当前 Verdi nWave；`bus.key[1].q`、`TOP.U_A.gen_x[0].cnt` 也可以 |
| `:cvwavegroup wr` | 将当前实例的 `wr_*` 信号加入 nWave，也可指定 `:cvwavegroup TOP.U_A.wr` |
| `:cvwavefsm [状态信号或完整路径]` | 选择状态机，将时钟、复位、当前和下一状态、直接转移条件加入 nWave |
| 可视选区 `:cvwave` | 将选中表达式引用的信号按完整实例路径去重后加入 nWave |
| `:verditcl {cmd}` / `:verdiclose` | 给运行中的 Verdi 发 Tcl / 关闭 Verdi |
| `:cvqf` | 从 Vim quickfix 历史按来源选 Lint、VCS 或 SpyGlass 报告。同一来源有多份时按新到旧选择 |
| `:cvstop {VCS\|SpyGlass\|Verdi}` | 停止后台工具（`Verdi` 等同 `:verdiclose`），名字不分大小写 |
| `:cvprojectrescan` | 重新读取被别的程序改过的工程文件、文件表和 `cavim.toml`，并重扫隐式项目。窗口重新获得焦点、`:!` 命令结束或 Vim 发现已打开的文件变了时，会自动在后台检查；修改或保存 RTL 后的后台编译（`background_compilation = true`）读到变了的文件，实例和引用也随之更新 |
| `:cvinfo` | 查看服务端状态（窗口按 `q` 关闭），当前工程的 `cavim.toml` 有错误时一并列出；没有 `cavim.toml` 时说明这一点，列出找到的 filelist，提示用 `:cvprojectnew` 生成（打开这样的工程的第一个文件时也提示一次）；`semantic` 一行说明语义诊断是编辑后自动做还是只在 `:cvlint`、`:cvlintall` 时做。服务端意外退出后显示 `stopped`，用 `:LspServer restart` 重新启动（不用重开 Vim） |
| `:cvinst [模块] [实例名]` | 不带参数时先列出工程里的模块供选择。在当前行（空行就地，和上下的代码之间各留一个空行；否则在下一行；光标在 `endmodule` 上时放到它前面；光标在端口表、另一个例化或 `always` 块里面时放到它后面）例化模块并由 AutoInst 填好全部端口，光标停在实例名；插入模式里 `<Tab>` 从实例名依次选中每个端口括号里的线名（`<S-Tab>` 到前面的参数值），直接打字替换，`<S-Tab>` 往回，最后一个端口之后停在 `);` 后面；模块名可 `<Tab>` 补全（工程里的全部模块），实例名默认 `U_<大写模块名>`（`inst_name`），不合 toml 的 `instance_pattern` 时取 `i_<模块名>` 或 `u_<模块名>`；本模块里别的实例写 `.clk_i,` 的端口也这样写。模块在当前配置未启用的 `` `ifdef `` 里时写明缺哪个宏和所在位置，工程里没有这个模块时说明，两种情况都不改文本。模块里位于 `` `ifdef `` 之下的端口照当前配置写，不带 `` `ifdef ``，提示列出哪些端口要手工放进哪个 `` `ifdef ``、哪些因宏关着没有写；对空的例化用 AutoInst 也一样。模块体里单独一行补全出模块名时同样展开（`inst_complete`），补全项显示端口数和所在文件。在行首输入模块或接口名的开头几个字母，工程里其他文件的模块也会列出；已 `import` 的包里的类型、枚举值、参数和函数在表达式里同样补全。`$` 后补全系统任务和函数，`` `ifdef``、`` `ifndef``、`` `elsif``、`` `undef`` 后只补全宏名；写完 `模块名 #(.` 就能补全参数名，不必先写实例名 |
| `:cvpath` / `:cvpath!` | 复制光标所在模块的实例路径（文件里只有一个模块时光标在哪里都行；写了多个模块时按光标位置，不在模块里时会说明），带生成块名和数组下标。展开树中的 `top.source_gen[3].u_gw` 等路径会保留下标。从 `:cvtree` 跳进来的窗口直接用那一行的实例，那一行在生成循环里时第一次用到会让你选；窗口记住选择，实例改名或删除后重新询问，`:cvpath!` 随时重选；直接打开的、被多次例化的模块弹出菜单让你选。设了 `[design] top` 时只列该顶层下的实例，不在其中时说明并给出别处的路径 |
| `:cvfav` / `:cvfavlist [过滤]` | 光标所在信号加入/移出收藏（按实例区分，也可以是生成块里的信号、结构体成员、子模块端口）；收藏列表里回车跳到源码、`Y` 复制 `路径.信号`、`d` 移除、`f` 过滤。按工程分开存放在 `~/.local/share/cavim/favorites/`，不改 RTL；行号变了按原行文字重新定位，找不到标 `[stale]`。收藏文件损坏时改名为 `.bad` 保留，不会被覆盖 |
| `:cvseq 起点 终点 [步长]` | 当前行（或选中的几行）作模板，按序号复制并替换 `{i}`、`{i:02}`（补零到 2 位）；例：`U_FIFO_{i:02} (.rd_data(data[{i}]))` 上 `:cvseq 0 3`。降序、步长都行，一次 `u` 撤销 |
| `:cvprojectnew [目录]` | 把随包的 `cavim.toml` 模板（`templates/cavim.toml`：默认的格式化配置（模块体顶格，class / interface / package 体内缩进一级，`always #5 clk = ~clk;` 这类短语句保持单行，函数调用和参数表超过 100 列折行；分行写的敏感列表、拼接、条件和 case 标签，合并后超过 100 列的保留原来的分行）、保存时不格式化、不在后台编译、常用 lint 规则（寄存器赋值要带 `#DLY`；`always @(...)` 不报警告，工程规定只用 `always_ff` / `always_comb` 时把 `no_raw_always` 改成 `true`，`tb/`、`tb_*.sv`、`*_tb.sv` 除外）、模块名大写）写到工程目录；不给目录时写到当前文件所在的 git/hg/svn 仓库根（否则当前目录），先确认，写完打开它。已有文件不覆盖；工程用的还是旧名字 `lazyverilog.toml` 时，改为询问是否把它改名（见[工程配置文件改名](#工程配置文件改名)）；`[design] vcode` 填目录里或下一层的 `.f`，有几个时先选一个（列出各自的文件数，每个最多数到 200，filelist 很多时后面的不数）；路径从 filelist 自己的目录算起时同时写 `run_dir`。工程自己的源文件写法一致时按测得的值写排版（最多看 80 个文件，没有明显多数的保留默认值）：缩进宽度、模块体是否缩进、`end else` 是否同一行、`;` 前有无空格、连接括号里有无空格；测了哪些写在提示和文件的注释里。命名规则和 `#DLY` 始终按本工具的默认规范，不用时在 `[lint.naming]`、`[lint.statement]` 里关掉，文件里写着改哪一行。端口、信号的命名规则因项目而异，模板里只有注释示例，在这个文件的 `[lint.naming]` 里按项目规范填写。写完立即通知服务端，不用重启 Vim：filelist 的 include 目录、宏和 lint 规则马上对已打开的文件生效 |
| `:cvrename [新名]` | 重命名光标处的符号，规则见“重命名” |
| `:cvnew {rtl\|top\|tb\|pkg\|if} [文件]`、`:cvnew 文件` | 按种类生成新文件骨架（文件名没有扩展名时加 `.sv`；只写文件名时由名字决定种类：`x_pkg.sv`、`x_if.sv`、`tb_x.sv`，其余是 `rtl`）（[RTL 命名规范](RTL_STYLE.md)）：文件头（含修改记录）、按接口分组的端口（默认提供 `in_valid`、`in_ready`、`in_data`）、按功能块分区的横幅、`parameter DLY = 0.1;`。模块名 = 文件名转大写，标识符里不能有的字符换成 `_`，数字开头的加 `M_`（`my-fifo.sv` → `MY_FIFO`，`2port.sv` → `M_2PORT`）；工程的 `cavim.toml` 另有规定时按它：名字符合 `module_pattern`（小写的工程写 `my_fifo`、`tb_x`），缩进按 `[format]`，`register_delay = false` 时不写 `#DLY` 和 `parameter DLY`；自己的模板原样使用。testbench 为 `TB_<名>`（去掉文件名的 `tb_` 前缀或 `_tb` 后缀），DUT 例化为 `U_DUT`。工程里有这个 DUT 时按它的真实端口填写：参数、信号声明、例化和输入初值，每个时钟域一个时钟（第二个起各有 `<时钟>_PERIOD`，与第一个没有固定相位）和一个复位；高有效的第一个复位用 `~rst_n` 接入，接口端口留 `TODO`；类型参数写成 `parameter type`，取工程里已有例化所用的包内类型，没有时用模块的默认值；包内类型的配置参数按名字写，例化用了别的配置时注释里写明；工程里没有时只写模块名和 `clk`、`rst_n`。在有模块的文件里直接 `:cvnew tb` 就为光标处的模块新建 `tb_<模块>.sv`，旁边有 `tb` 目录时放进去。FSDB 波形在 `` `ifdef FSDB_DUMP `` 里。给文件名时打开它（写法同 `:e`，可用 `$变量`、`~`、`%:h`、`\ `；新文件或空文件才填模板），填好的缓冲区算已修改，`:wa`、`ZZ` 会写盘；不给时作用于当前空缓冲区，缓冲区非空则拒绝。`.v` 只有 rtl/top/tb。新建空 `.sv`/`.v` 文件直接用 rtl 模板，`.svh`/`.vh` 用头文件模板；`:e 新文件` 只是打开，没有改动就不算已修改，直接退出不留下文件。`<Tab>` 依次填描述、模块名、第一个接口组、第一个功能块 |

展开树按需编译当前工程的文件表、宏、头文件和已打开的缓冲区，关闭后台编译也能使用。请在 `cavim.toml` 的 `[design]` 下设置 `define = ["DISABLE_SV_ASSERTION"]` 等工程宏，文件表中的 `+define+` 同样有效。标题中的 `[submodule defaults]` 表示以子模块为根，采用该模块的默认参数（设了 `[design] top` 时一并写出顶层，`whole tree: in CHIP_TOP`）。要看父实例的参数覆盖，请从设计顶层运行。未知模块、展开错误或遍历上限（500 万个实例、30 秒或 4 GB）可能导致缺项，树中会标出 `<incomplete>`，标题写 `[incomplete]`，命令行同时说明第一处原因；在这样的树里过滤，标题写 `N hits in an incomplete tree`，0 不代表设计里没有。查看源码中的所有分支请用 `:cvtree`。

**大工程实例树**（源码树、反向树和展开树）

- 超过 256 个节点时默认先显示根和第一层，每个父节点一次加载 128 个直接子节点。标题统计完整层次（含根）。`[+32]` 表示还有 32 个直接子节点，光标放到这一行按 `+` 加载。`zc`、`zo` 折叠或展开已加载的分支。
- 按 `f` 输入模块名、实例名或路径片段，如 `u_core.u_fifo`，区分大小写，按字面匹配。过滤覆盖尚未加载的节点，并保留祖先路径。命中过多时继续按 `+` 加载。输入留空取消，按 `F` 恢复原视图。
- 按 `r` 刷新。能找到原实例时，保留已加载的页、折叠、光标和滚动位置。`Y`、回车及 `K` 仍按实例行操作。`[+N]` 是延迟加载标记，`<incomplete>` 表示服务端展开不完整。

SV 缓冲区默认映射（`g:cavim.mappings = 0` 可关闭）：

| 键 | 动作 |
|---|---|
| `gd` | 跳转定义。经接口访问的结构体成员（`bus.data.uuid`）、modport、filelist 或 `cavim.toml` 里定义的宏（跳到定义它的那一行）也可以；在灰色的非激活代码里跳到所在模块的声明，模块里没有声明时提示 `inactive code (`ifdef NAME)`。服务端 10 秒内没有回答时提示 `no answer from the server, try again` |
| `gr` | 引用列表。光标在接口例化名或 modport 名上时，只列这个例化或 modport 的声明和使用 |
| `K` | 在实例名、参数、端口或层次树行查看实例位宽，其他符号沿用 LSP hover。接口端口显示接口类型、modport 和数组维度，接口名显示它的 modport。树的根不是顶层时，按根模块的默认参数展开；默认参数下不存在的实例会说明原因 |
| `<leader>rn` | 重命名（`:cvrename [新名]`，旧名 `:LspRename`），改动留在缓冲区，`:wall` 一起保存，`:cvundo` 在所有文件里一起撤销。规则见下文“重命名” |
| `<leader>ca` | 代码动作 |
| `<leader>f` | 格式化 |
| `<leader>rt` | RtlTree |
| `<leader>rw` | AutoWire |
| `<leader>vd` | 在 Verdi 里显示当前位置 |
| `]d` / `[d` | 下一个 / 上一个诊断（到头后回绕，可带计数） |
| `<leader>d` | 当前文件的诊断列表（location list） |
| `<leader>pd` / `<leader>pr` | 在弹窗里预览定义 / 引用，焦点和光标不动 |
| `<leader>o` | 打开或关闭代码大纲（`:cvoutline`）。按 RTL 的种类分组：参数、端口、例化、过程块、类型、信号等。大纲里 `q` 关闭并回到进入前的窗口、光标和视图，回车跳转 |
| `<leader>+` / `<leader>-` | 按语法逐级扩大选区（普通和可视模式）/ 逐级缩小回去（可视模式） |

表中任何一个键，用户在同一模式下已有映射（全局或缓冲区）时都保留不动（记在 `b:cavim_nav_kept`）；功能仍可用对应的命令，如 `:cvformat`、`:LspGotoDefinition`。

`Ctrl-]`、`Ctrl`+单击、`:tag 名字` 也跳到定义，`Ctrl-T` 返回。服务端不知道的名字仍查 `tags` 文件；自己设过 `tagfunc` 时不改。

打字时，注释写到工程的 `[format] column_limit` 才换行（没设时按 Vim 默认的 78 列；自己设过 `textwidth` 时不改），`///` 注释换行后仍以 `///` 开头。gvim 的“打开文件”窗口默认列出 `.sv`、`.svh`、`.v`、`.vh`。

**写入前语法检查**　改 RTL 的命令（改名、Connect、AutoInst、AutoWire、`:cvupdate`、跨文件格式化等）写入之前，服务端先按改后的文本只解析这次要改的文件，不展开设计，也不在输入时运行。如果改动会新增语法错误，列出文件、行号、错误和改后的那一行，默认取消，取消时任何文件都不变。文件里原有的错误不算。没有检查成（服务端没有应答、报错、已经退出，或版本太旧没有这项检查）时写明原因并询问，同样默认取消。保存时的自动格式化和 AutoArg 不提问：会新增语法错误或没有检查成时，按原样保存并提示。58 个文件的改名约多花 0.1 秒。只查语法，位宽、未声明等仍看 `:cvlint` 和后台编译。

**预览确认**　预览比窗口长时，提示行显示还有多少行（`+42 lines, j/k scroll`）。回答之前可用 `j`/`k`、上下键、`Ctrl-D`/`Ctrl-U`、`Ctrl-F`/`Ctrl-B`、`PageDown`/`PageUp`、`g`/`G` 和滚轮翻看；与按钮字母相同的键仍是回答。

**寄存器生成**　在当前模块的 `cur_st`、`nxt_st`、`wr_cur_st`、`wr_nxt_st` 或 `cnt`、`nxt_cnt` 声明处执行 `:cvaction` → AutoFF。两端可分行声明。只写入 `always_ff` 块；模块里只有 `always @(posedge …)` 时菜单把 AutoFF 列为不可用并给出原因。AutoFF All 仅处理光标所在模块。若存在多个来源或时序块，先选择来源和目标块。状态复位必须选枚举值或输入明确的编码。预览确认后才写入，已手写的分支保持不变：按位、按成员、在拼接里赋值，`+=`、`++`，以及由例化输出驱动的寄存器都算已赋值。包里声明的枚举同样要选复位值。两个都声明过的 `x_d` / `x_q` 不用设置，也按一对寄存器处理。其他寄存器名写在 `[autoff] register_pattern`（正则，例如 `"_reg$"`，两个信号写在同一条声明里，默认 `^r_`；设了以后 `x_d` / `x_q` 也只按这个正则找），没有可插入的内容时提示里也写着，详见[约束和示例](RTL_STYLE.md#工具适配)。

**接口生成**　AutoInst 保留手工表达式和显式空接，沿用已有的同组前缀；已有的例化缺端口时只插入缺的几行，其余不动。由别的参数算出来的参数（如 `ADDR_DEPTH = $clog2(DEPTH)`）不写，提示里写明。所在模块里有同名、同类（值或类型）的参数时，直接连这个名字，提示里也列出。没有驱动的线网在 AutoWire 预览里写着 `nothing drives it yet`，不声明。AutoWire 按首次映射顺序收集有驱动的实例信号。`:cvinterface` 和 `:cvconnect` 为 `U_ISP.out_data → U_DMA.in_data` 推荐 `isp_data`，反向 `U_DMA.in_ready → U_ISP.out_ready` 推荐 `isp_ready`。可以改名或取消，连接仍逐对处理。

**AutoWire**　位宽按例化处的参数值计算，参数写在子模块头部、模块体内或由 `defparam` 覆盖都可以，类型参数也会代入。例化数组（`u_k [3:0]`）的连线按实例个数放大，有符号表达式的目标写 `signed`，接 `inout` 的写 `wire`。位宽里有父模块看不到的名字（如子模块自己的函数）时写 1 位并注明 `// TODO: width unknown, check (子模块里的写法)`；有符号和无符号驱动混用时注明 `// TODO: signed or not, check`。和、积按下面的规则定位宽：几个 1 位信号相加取放得下总数的位宽（`f[0]+f[1]+f[2]+f[3]` 写 `[2:0]`）；两个向量相加或相乘按较宽的操作数写，并注明 `// TODO: width of a sum, check (up to [8:0])`，括号里是不丢进位要的位宽（预览里这条注释另起一行）；读它的位选或子模块输入口正好用到进位时直接写到进位；`cnt + 1`、`cnt + en`、`a - b` 和 `cnt`、`a` 同宽，不加注释，除非别处读了它的整个范围（`[7:0]` 的信号读 `s[7:0]`，说明原来可能更宽）。本模块的函数调用取函数返回值的位宽。驱动给不出位宽时，按读它的常数位选、否则按所接的最宽输入口写，注明 `(as it is read)`；读的位超出驱动的位宽时写到读的最高位并注明；1 位信号按 `x[0]` 读时写 `[0:0]`。工程刚打开、索引还没建完时先等索引，超过 20 秒则提示 `the project is still being indexed; try again in a moment`。位宽里的宏按文件里的写法写一次；宏体里用到子模块自己的名字时写展开后的内容，父文件没有定义的宏不写，注明 TODO。`x[0] = …` 按驱动的位宽区分位和数组元素（`logic [4:0][31:0] x`），分不清时注明 `(bits or elements)`。端口第一维为 `[0:0]` 时按父模块的用法决定是否保留。宏或 `` `include`` 生成的声明、接口数组都算已声明。声明放在首次使用之前最近的一条完整声明之后，不进 `` `ifdef`` 块。接口实例、枚举成员、参数和 genvar 接在端口上不算缺少声明。以下信号不声明，只列在预览的 `Failed to add:` 下：未启用的 `` `ifdef`` 分支已声明的信号（声明一次会与它重复）、模块不在工程里、模块没有这个端口、在 generate 循环里整个驱动的信号（应在循环体内声明）、首次使用与模块头写在同一行。

**AutoArg**　端口表里已有的端口保持原顺序（位置例化不会错接），缺的补在末尾，模块体里没有声明的端口去掉。未启用的 `` `ifdef`` 分支里出现的端口名和宏展开出的端口不去掉。端口表已完整时不改。有注释、`` `ifdef`` 或 `{a, b}`、`.p(x)` 这类端口的表保留原文，只补名字。只在 `` `ifdef`` 里声明的端口不会自动加入，会提示手工处理。`[autoarg] autoarg_on_save = true` 时保存只补缺少的端口，从不删除或调换；没有处理的情况在保存后提示一行。

**AutoInst 与 AutoFunc**　AutoInst 重排连线时，端口表里的注释跟随各自的连线；模块名和端口表之间有注释时不可用。已写的参数值连同宏原样保留。连线表里当前展开为空的宏（如 `` `SCOPE_IO_BIND (0)``）留在原来那条连线前；放不下时不可用并注明原因。由宏产生的连线（如 `` `UNUSED_PIN (x)``）按原样保留。按位置连接、`.*`、实例数组、找不到的模块等不能展开的例化，菜单里标为不可用并注明原因。参数全列时，默认值用到父文件没有定义的宏的参数不列出（仍取默认值），菜单标题和 `:cvinst` 的提示会说明。AutoFunc 可用于表达式里的调用，函数所在的包文件不必打开；省略的默认参数不补，`.v` 文件里按位置写参数。调用里有注释、参数多出或名字不对、同名函数参数不一致、调用写在宏的参数里、工程里找不到这个函数时不可用，并注明原因。`obj.f(...)` 要求所有同名函数的参数都一致。

**快速修复**　`.v` 文件不提供 `4'(x)` 这类 SystemVerilog 转换，符号转换写 `$signed()`、`$unsigned()`。

**接口示例**　在 Verilog 或 SystemVerilog 文件里输入 `fifo`、`stream`、`isp` 或 `axi`，按 `Ctrl-j` 展开成组的内部信号。用 `Tab` 逐组改名前缀，同组信号一起更新。`fsm` 使用 `cur_st/nxt_st`。详见[片段表](EXTRAS.md#代码模板)。

**Demo**　打开 [chip_top.sv](../demo/rtl/chip_top.sv)。`in_valid` 和 `in_ready` 同时为高时接收一个字节。`cfg_mode` 在 FIFO 出队时选择直通、加一（1）或左移一位（2）。UART 每帧开始时采样 `cfg_div`，每位持续 `cfg_div + 1` 个时钟，`sts_busy` 表示 UART 正在发送。旧版合并的配置和状态端口已拆换，使用旧 Demo 的测试平台需要同步调整。

**工程配置切换**　同一工程有多种构建方式（仿真、综合、FPGA、单元测试）时，在 `cavim.toml` 里各写一段：

```toml
[design]
vcode = "sim.f"
define = ["SIM"]

[profile.syn]              # 写了的键替换 [design] 的同名键，没写的沿用
vcode = "syn.f"
define = ["SYNTHESIS"]
top = "chip_top"           # 同时作为 VCS、SpyGlass、Verdi 的 -top，优先于 [eda] 的 top
```

- `:cvprojectswitch syn` 切换，省略名字时从菜单选，`:cvprojectswitch -`（或 `design`）回到只用 `[design]`。还没打开过 RTL 文件时（例如正在编辑 `cavim.toml`）也能切换，只是不列差异，之后打开的文件直接用新配置。切换后列出 top、文件表、宏、include 目录和源文件的差异，并提示找不到的文件。编辑器诊断、跳转、层次树、Connect 立即改用新配置，已打开的层次树窗口标上 `[old profile, r: refresh]`，服务端读完新配置后自动换成新的层次（`:cvtreeelab` 的窗口要按 `r`），VCS、SpyGlass 和 Verdi 从下次运行起使用。已打开的 Verdi 属于旧配置时，`:verdi` 会先问是否重启。
- `:cvproject` 查看当前配置，`:cvproject syn` 查看另一个但不切换，`:cvproject - syn` 比较两个。报告列出嵌套文件表、每个宏和 include 目录来自哪个文件、被覆盖的宏、缺失文件，以及编辑器不处理的工具选项（如 `-timescale`）。
- 选择保存在 `<工程根>/.cache/lazyverilog/profile`，重启后仍有效，不修改 toml。同一工程开着的另一个编辑器在窗口获得焦点或切换文件时跟着切换，并给出提示。各配置的工具输出分开，放在 `<eda.workdir>/profile-<名字>/`。Lint 基线也按配置分开。
- `run_dir` 写仿真运行目录。文件表里的路径相对运行目录时要写（`cd sim/work && vcs -f ../flist/sim.f`），`:vcs`、`:spyglass`、`:verdi` 会在那里以 `-f` 运行。没写时编辑器会根据文件位置推断并在 `:cvproject` 里提示，工具不会用推断的结果。
- 文件表支持 `/* */` 注释、环境变量、`-f`/`-F` 嵌套、`+incdir+`、`+define+`、`-v`，以及 `-y 目录` 加 `+libext+.v`（只收录被用到、又没在别处定义的模块）。没设置的环境变量会在 `:cvproject` 里列出，需在启动 gvim 前设好。`vcode = [...]` 直接写在 toml 里时，每行的写法相同，包括选项里的路径在内都相对 toml 所在目录，VCS、SpyGlass、Verdi 得到的文件和目录与编辑器一致。
- 在 Vim 里保存 `.f`、`.fl`、`.vf`、`.flist`、`.lst`、`.vc` 等文件表后立即生效。其他名字的文件表、通配符目录和 `-y` 目录里增删的文件，以及在 Vim 外的改动，在下次打开或保存 RTL、运行 `:cvlint`、`:cvlintall` 等工程命令时发现。要马上生效用 `:cvprojectrescan`。
- `[compilation] background_compilation` 默认 `false`：输入、保存、撤销只重新解析当前文件，不编译工程，编辑器里显示语法和 lint 规则的诊断。未声明的名字、位宽、端口不匹配、缺少的模块由 `:cvlint`、`:cvlintall` 当场检查；`:cvdriver`、`:cvwidth`、`K`、层次树、`:cvimpact`、`:cvupdate` 等命令需要时自己展开，结果与打开时相同，代价是修改后第一次用要等。写 `true` 时停止输入后自动编译，这些诊断直接标在编辑器里，占用 CPU 和内存；已有的 toml 写着 `true` 的照旧。`:cvinfo` 显示当前是哪一种。
- 文件表第一行放宏定义文件（如 `cpu_cfig.h`、`defines.v`）时，后面所有文件都能看到这些宏，包括没打开的文件。`background_compilation` 开或关都一样：关着时服务端只读文件里的宏定义，不编译。
- `[design]` 的 `top` 是设计顶层，用于编辑器自己的展开和 SpyGlass，不传给 VCS 和 Verdi（它们的顶层通常是 testbench，写在 [`[eda]`](#工程的-eda-选项)）。在 vimrc 里设了 `eda.filelist` 时，工具始终读那个文件表，也不用 toml `[eda]` 里的运行参数，`:cvproject` 会提示。

**增量 Lint**　在工程源文件中执行 `:cvlintbaseline`。修改后运行 `:cvlintnew`，用 `:cvlintnew all` 查看新增、存量及已解决项。已解决项指向基线中的旧位置。`:cvlintnew`、`:cvlintchanged`、`:cvlintreport` 末尾可加 `functional`（功能）、`connection`（连接）、`width`（位宽）、`synthesis`（综合）、`style`（风格）或 `naming`（命名），例如 `:cvlintchanged lines width`。分类依据服务端规则前缀和消息关键词，保留原文。用 `:cn` 或 `:cc` 跳转。

`:cvlintchanged` 需要系统 Git。先保存修改，再与 HEAD 比较，包含暂存、未暂存和未忽略的未跟踪文件。新文件按整文件处理，纯删除行没有当前行号。仅显示工程文件表内产生的诊断，RTL 不在 toml 目录下（`sim/cavim.toml` 与 `rtl/` 并列）时同样按文件表算。其他三条命令无需 Git，可分析未保存的 RTL。基线按工程根目录、当前 profile 和 `cavim.toml` 里影响诊断的设置（`[design]`、`[profile.*]`、`[lint*]`）隔离，改变这些设置后需重新建基线，注释、空行和其他段的改动不影响。文件表改动后仍与最近一次基线比较，消息里注明 `baseline of an older filelist`（只看 `vcode` 指定的那一份，`-f` 嵌套的文件表改动不注明）。相同文件、级别、规则和消息按出现次数配对。一处修改使它下面的各条都移动同样的行数，据此找出原有的各条，新增的一条报在它自己的行上；没有别的依据时取最近的。单纯移动行号不会算作新增。

增量指报告筛选和差异对比。服务端仍按工程执行完整检查，每次请求都同步计算语义诊断，与后台编译是否打开无关。`:cvlintreport` 读取最近一次成功检查的快照，切换工程或配置后需重新检查。原有 `:cvlint`、`:cvlintall` 不依赖基线。文件表里有文件不存在时不能存基线，消息会给出文件名，`:cvlintall` 照常检查其余文件。

语义检查先按默认参数单独看每个模块，再从顶层展开整个设计，补充两类问题：实例参数才会启用的 generate 分支里的错误，以及文件表里没有定义的模块、包和类（未知模块为警告，常是没列出的厂商单元）。第二步只对有文件表的工程做。工程里没有例化的模块，只因参数默认值才出现的越界（如默认 `LATENCY = 1` 时的 `pipe[LATENCY-2:0]`）略去并在消息里写明条数；与参数无关的越界照常报告。没有设置 `[design]` 的 `top` 时，带参数的顶层模块之下只补充与参数取值无关的错误（未声明的名字、不存在的端口、参数、成员，未知模块等），因为默认参数未必是实际用的值；略去的条数在 `:cvlint`、`:cvlintall` 的消息里给出。`top` 写的模块不存在时，消息和 `:cvproject` 都会指出。

一个信号有几个驱动时也报错，跨实例和 interface 的也查：两个 `always_ff`/`always_comb`、`initial` 加 `always_ff`、过程块加 `assign`、同一变量的两条 `assign`、对输入端口赋值。标准允许的不报：两个普通 `always` 写同一变量、一根 `wire` 上的多条 `assign`、分别驱动不同的位。

**协议和时钟域**　在父模块内运行 `:cvconnectcheck U_A.out U_B.in`，也可在两个路径前指定 `axi`、`apb`、`axis` 或 `stream`。报告列出两侧展开类型和位宽，检查已有连接转换前的实参。`:cvconnectgroup`、双实例表 `gC` 和 `:cvconnectexport` 自动检查。缺少基线字段会提示，允许只接部分接口。重复字段、角色冲突会阻止应用。方向、宽度、类型或隐式转换冲突的字段须先排除。默认线网为四态，禁止直接连接二态 `bit` 端口。interface 端口不检查信号，也不写入：两端接同一个 interface 实例、modport 不同时写 `connected by 实例名`，两端 modport 相同时指出，其余写 `interface port, not checked`；预览里默认不选。详见[字段约定](RTL_STYLE.md#接口与顶层连线)。

`:cvconnectcheck` 只读，也可用于被多次例化的模块和 generate 里的实例（显示其中一处的展开结果）。组名带 `axis`、`axi` 但没有对应协议字段时，按实际字段判断。接常数的端口不算隐式转换。

检查器从组专用或通用 `clk`、`aclk`、`pclk`、`hclk` 输入（可带 `_i`、`i_`，`s_axis_rx` 组依次找 `s_axis_rx_clk`、`s_axis_clk`、`s_clk`，都没有时取模块唯一的时钟，`clk_en`、`dla_clk_ovr_on_sync` 这类时钟控制信号不算时钟）沿简单标量连线追到共同父层。无法判断时显示 `unknown`。两个不同的时钟网按潜在跨域处理。可用 `clock_domains` 同时指定两端的域名，只配置一端时域名和推断网名按不同来源处理。跨域连线须输入 CDC 方案并再次确认，回车默认取消，`auto_confirm` 也不能跳过。工具只生成直接连线，不插入同步器，不验证方案，不代替 CDC 签核。

**同层接口组连接**　在父模块内执行 `:cvconnectgroup U_ISP.out U_DMA.in isp`。`<Tab>` 依次补全实例名和它的端口组前缀，不带参数时提示写法。只去掉完整的 `out_`、`in_` 前缀，按剩余字段精确配对。整组端口都带方向标记时（`cfg_awvalid_i`/`cfg_awready_o`，或 `i_wb_cyc`/`o_wb_ack`），标记不算字段名，`outport0_awvalid_o` 能接 `cfg_awvalid_i`；有一个端口的标记与方向不符，就按原名处理。两端字段只差大小写时按小写配对。`out_data` 和 `in_data` 通过 `isp_data` 正向连接，`in_ready` 通过 `isp_ready` 反向驱动 `out_ready`。AXI 示例为 `:cvconnectgroup U_DMA.axi_mst U_DDR.axi_slv dma_axi`。

预览中 `m` 打开多选菜单，切换字段后选 Done，或用 Select safe fields 仅选无冲突项。`f` 折叠或展开，`p` 翻页，`y` 应用，`Esc` 取消。未匹配和已接好的字段默认跳过。选中项有方向、位宽、类型、旧连接或线名冲突时整组不写，预览不关，可以接着用 `m` 去掉冲突项。只修改当前缓冲区，`:cvundo` 整组撤销。

新线的位宽优先用父模块的参数写（`wire [DATA_W/8-1:0] isp_strb;`），服务端核对过数值才采用，以后改参数不会截断。用到模块体内的 `localparam` 时，声明放在它后面。位宽用到 package 常量或 package 函数时照原样写（`[pk::KW-1:0]`）。所需的 `localparam` 来自模块体内的 `` `include `` 或 `` `ifdef `` 分支时，声明放在 `` `include `` 或 `` `endif `` 后面，两端实例也在该分支里时放在分支内。跨层连接的各层端口同样如此。写不成参数时用数字，宏也写成数字，并在预览里列出字段和原因（参数在声明处不可见，或由宏、package、函数决定），以后改这些量时要同时改这个数字。

设计里别处有错误（缺厂商单元、参数组合不合法等）不影响使用，预览会给出数量和第一条。父模块或两端端口表里的错误会阻止写入，并指明文件和行号。未知模块、缺 `` `timescale ``、先用后声明不阻止。

父模块被例化多次时可以同层接线，改动对它的所有实例生效，预览写明数量和路径。每个实例里两端都要匹配，新线的位宽写法也要对所有实例成立（如 `[W-1:0]`），否则该字段算冲突。导出和跨层连接要加端口，仍要求模块只展开一次；否则提示写明办法：把 `cavim.toml` 的 `[design] top` 临时改成该模块再执行，做完改回（此时位宽按该模块的默认参数算，预览里的数字要核对），或用 `:cvconnect` 逐个端口连。

要求两端是直接子实例，使用具名或空端口表。支持标量和 `logic`/`reg` 压缩向量；多个压缩维（`logic [1:0][7:0]`）按数字范围写出并在预览里注明，`.v` 文件里不写。结构体、枚举等类型写 `type not supported`，两端类型真正不同才写 `type conflict`。位置连接、`.*`、展开不完整时拒绝写入。同一会话打开多个工程时，父文件须归属明确的工程，请核对 `cavim.toml` 和文件表。展开和位宽只核对当前宏配置，切换配置后请重新检查。端口表里其他 `` `ifdef `` 分支中的内容也会读：端口在另一分支里已经连接，或某一端的连接全部写在 `` `ifdef `` 里（加逗号总有一种配置出错）时，该字段算冲突。后一种情况请先在 `` `ifdef `` 外写一个连接。每个分支里各有一个同名的完整例化，或某个空的 `.p()` 在别的分支里也有时，只能改到启用的那一个，所以同样算冲突（`` stands in another `ifdef branch too, connect each by hand ``），请在每个分支里手工连接。空的 `.p()` 只在一个分支里时写 `` stands only inside `ifdef X, delete it first ``，删掉它再运行就会写在各配置都有的位置。

同一个例化在各配置里、或者对综合来说写法不一样时，也不写这个字段，并说明原因，请手工连接：例化名和 `(` 之间有 `` `ifdef ``（`` has an `ifdef between its name and its list ``）；各分支里的模块不同（`` is another module in another `ifdef branch ``）；各分支给的参数不同，而不能证明这个字段的位宽或类型与这些参数无关（`` has other parameters in another `ifdef branch ``）；连接的括号里有 `` `ifdef ``（`` has an `ifdef inside its connection ``）；空的 `.p()`、已有的连接或整个例化在 `translate_off` 和 `translate_on` 之间（`stands between translate_off and translate_on`），而另一端不在里面；位宽用到的 `localparam` 在后面的另一个 `` `ifdef `` 里又声明一次（`` is declared in another `ifdef further down ``）。`:cvconnectexport` 和跨层连接对中间各层的例化也这样检查。参数按字段判断，能证明类型与不同的参数无关才连接：1 位、固定范围、`包名::名字`、各分支写法相同的参数，以及由这些得到的子模块 `localparam` 和 `typedef`。其余一律拒绝：`import` 进来的名字（请写成 `包名::名字`）、端口和线网名（`$bits(m_data_o)`）、枚举成员、函数、宏、带反斜杠的名字，以及找不到声明的名字。`` `ifdef `` 里的 `defparam` 也算参数不同。参数写法相同时，如果父模块文件里有 `` `ifdef ``（文件头的防重复包含不算），写法里的名字也要能证明在各配置里一样：在 `` `ifdef `` 之外只声明一次的 `localparam`、`parameter`、`typedef` 和宏，`包名::名字`，从总是有效的 `import` 或 `` `include `` 得来的名字（头文件里的 `` `ifdef `` 不看），以及在 `` `ifdef `` 之外只写一次、里面没有 `` `ifdef `` 的函数。线网和端口的 `$bits`、`type`，只有它在本模块里、`` `ifdef `` 之外、用一行声明一次，而且类型里的名字也都能证明时才算；层次路径（`u_cfg.CW`），接口参数，类里的常数，都不算能证明，也按参数不同处理；只有新线的位宽写的就是这个名字（`[W-1:0]`）时照常连接。子模块自己的参数或 `localparam` 在它的文件里按 `` `ifdef `` 有不同的声明、而端口位宽用到它时，同样拒绝，并写出它的名字（`` u_src has another DW in another `ifdef branch of its module ``）。各分支里的模块不同时，整个例化都不连接。

**整组导出与跨层连接**　把光标放在要导出到的模块，或两端的共同父模块内。路径从该模块向下写，也可带当前模块名。两种命令共用上面的多选、翻页和确认键。

- `:cvconnectexport U_ISP.U_SRC.out isp` 逐层导出 `isp_data`、`isp_valid` 等输出，`isp_ready` 作为输入向下传。
- `:cvconnectgroup U_ISP.U_SRC.out U_DMA.U_DST.in isp` 在两侧补齐端口。若源输出已接 `local_data` 且确认是单驱动、等宽、同符号性的简单信号，则保留原线及其负载，另加 `assign isp_data = local_data;`。已有输入绑定、复杂输出表达式、多驱动或同名声明会阻止选中项写入。
- 预览按文件列出保存状态、实例路径和端口数量。涉及的文件中有可见文件时，所有文件都留在缓冲区（`:wall` 一起保存），否则遵循 `autowrite_workspace_edits`。使用 `:cvundo` 一次撤销整组。重复执行时已有同名声明会被拦截。
- 叶子端口（或要分接的线网）只在 `` `ifdef PERF `` 里存在时，新端口、线、连接和 `assign` 都写在同样的 `` `ifdef `` 里，宏开着关着都能编译，预览行尾注明 `` inside `ifdef PERF ``。`:cvconnectgroup` 同层连接也一样。条件在某个要改的文件里不成立（宏只在叶子文件里定义）、两端的条件互斥，或任一端已有写在条件外的空连接 `.p()` 时，该字段算冲突并写明原因。例化或模块的开头写在 `` `ifdef `` 的几个分支里、端口表接在 `` `endif `` 之后时，新内容写在 `` `endif `` 之后，线声明在模块开头的 `import` 之后。连接或端口全部在 `` `ifdef `` 或 `translate_off` 里时没有合适的位置，不写入并说明先补哪一个。要加端口的模块在每个分支里各有一个完整的端口表时拒绝（`` has a complete header in each `ifdef branch ``），请手工写。源输出在各分支里接不同的线时，`:cvconnectexport` 把端口和 `assign` 写在那个分支的条件里，跨层连接算冲突。某个输入只在条件内才有驱动时预览会提示。
- `:cvconnect`（含 `+ New port` 和各层穿透端口）和 `:cvinterface` 的 `C` 同样处理：端口、它的连接、所接的线网或例化本身在 `` `ifdef ``、`` `ifndef ``、`` `elsif ``、`` `else `` 里时，写入的内容都放在同样的条件里，预览写明 `` Everything new stands inside `ifdef PERF ``。目标输入原来的连接留在 `` `else `` 里。两端在不同的 `` `ifdef `` 里、条件不是单个宏，或条件在途中某个模块的文件里不成立时，说明原因，不改任何文件。线名已在未启用的 `` `ifdef `` 分支里使用、而那个分支可能与新线同时存在时也拒绝。
- 新端口沿用叶子端口的方向标记（`isp_awvalid_o`）。中间模块在别处也被例化时（包括不在当前顶层下的），预览列出那些会悬空的位置。其中有按位置连接的例化时，新端口会使它的连接错位，因此不写入并给出文件和行号，请先把它改成 `.port(signal)`。
- 仅处理当前宏配置中路径唯一的普通实例。新增端口支持 ANSI 端口表、空括号和无端口表的模块。共享中间模块、generate 或数组路径、位置连接和 `.*` 暂不支持。导出只到当前模块，外部调用方需自行接入新端口。

**重命名**　`<leader>rn` 或 `:cvrename 新名` 改掉整个工程里的同一个符号，或者说明为什么不改：

- 一起改：宏名在 `` `ifdef `` / `` `ifndef `` / `` `elsif `` / `` `undef `` 和其他宏定义（含参数的默认值）里的用法；`bind` 到该模块的连接；`'{字段: 值}` 里的字段名、经 typedef、多级结构体或数组访问的字段，下标不限个数（`x[i][j].valid`、`x[i].hdr[k].len`，压缩、非压缩维都可以，下标之间可以换行或有注释）；接口端口（`bus_if.slv`）和 `virtual` 接口的类型名；经实例路径访问的信号（`u_core.u_chk.n`）和 `defparam`；经接口端口使用的类型（`typedef bus.data_t x`）；写在宏参数里的接口信号（`` `UNUSED_VAR (bus.valid) ``），包括经子模块接口端口或接口数组访问的；未启用的 `` `ifdef `` 分支里能确定归属的旧名（包括包里各分支都声明的同一个参数）；`endmodule : 名` 等结尾标签；按名调用函数或任务时的 `.参数(…)`；函数体内作为返回值使用的函数名（`f = …`、`f[0]`）；宏定义体里能确定归属的旧名：定义体直接写出模块名的例化里，该模块的端口和参数（`` `define FF(q, d) DFF u (.D(d), .Q(q)) ``），以及 `` `define `` 写在该模块内部、又只在该模块内使用的宏（`` `define RST rst_n `` … `` `undef RST ``，每处使用按它前面最近的 `` `define `` 判断）。宏参数展开后既是端口名又是信号名时（`` `CONN (clk) `` 展开为 `.clk (clk)`），把该调用写成展开后的连接（`.ck (clk)`）；参数还被拼接成别的名字时（`` `UNUSED_PARAM (W) `` 展开为 `localparam __W = W`），只有拼出的旧名（`__W`）在整个工程里没有别处使用、新名也没有被占用，才改该参数；参数同时放进字符串时（断言信息、`sync_set_reset "clr"` 之类的综合指令）照常修改，字符串随之改变。其余情况（展开后不是单独一个连接、各个 `` `ifdef `` 分支的定义不一致等）不改该参数，作为宏里要手工改的位置询问并列出。`.*` 连接会补成显式连接。在 module 里面 `` `include `` 的头文件里声明或使用的名字，所有包含它的文件一起改。端口只在某些 `` `ifdef `` 分支里声明时（例如 AXI 配置下是内部信号、AHB 配置下是端口），补上的连接写在同样的 `` `ifdef `` 里，两种配置都能编译；如果这个宏在工程里有 `` `undef ``、由声明端口的文件自己定义，或例化所在的文件从不判断它，就无法确定，此时只列出这一处（当前配置有该端口时照常补上并列出）。
- 例化名：声明（各 `` `ifdef `` 分支的都改）、本模块里的用法，以及别的文件里确定通到这个实例的层次路径（testbench 的 `u_dut.U_FIFO.cnt`）。字符串、宏定义体、`bind` 和不能确定的路径列出来不改。SDC、Tcl 等脚本不检查，改名后的提示会说明。
- 不动：拼写相同但不是同一个东西的名字，例如另一个包里的同名枚举值、与接口或模块同名的端口和实例、与类型同名的线、内层循环自己的 `i`。
- 拒绝并说明原因：新名不是合法标识符或是关键字；新名在用到该符号的某个作用域里已经使用（两个信号会连成一个，或被内层的同名声明截走）；光标下不是名字、名字在当前配置未启用的 `` `ifdef `` 分支里或在宏定义体里，或找不到它的声明；光标处的名字不能确定是哪一个声明（写出两处位置，请从要改的那个声明处开始）；块标签和 modport 名（从声明处或任何一处使用都一样）；由宏、`bind` 或 include 的文件写出的实例；基类或派生类里有同名 `constraint` 的 `constraint`（一个会取代另一个）；`cavim.toml` 里 `define` 定义的宏；由宏拼接出来的名字（如 ``` r_``n ```）；某处 `.*` 会因此把原本取默认值的端口接到同名信号上；几个模块包含同一个头文件，头文件里的这个名字在各模块里是各自声明的信号（写出另一处声明的位置）；类里的名字可能来自工程里找不到的基类；工程在 20 秒内还没有索引完（稍后再试）。
- 只列出、不改：其他宏定义体和宏参数默认值里的旧名（宏定义在头文件里或模块之前，或者别处也在用），以及不能确定归属的旧名：基类不在工程里（例如没有列入 UVM）的类里与外面 module / package 同名的名字、宏参数里 `x.valid` 的 `x` 查不到类型、`x` 的类型是 `parameter type`（各处例化可以给不同的类型）、经类句柄多级访问或函数返回值直接取的字段（`h.q[0].len`、`f(x).len`）、赋给数组元素的多层 `'{字段: 值}` 里的字段名。改之前就在预览窗口列出（`文件:行: 原文`）并询问（`3 places may use the old name and stay as they are; rename anyway?`），`y` 继续，回车取消，取消时不改任何文件；改完后再列一次，同时放进标题为 `Cavim Rename` 的 quickfix 列表（`:cfirst`、`:cn` 逐个跳转，原来的列表用 `:colder` 找回），需要逐个查看。当前文件的排在最前，最多列 200 处，最后一行写明还有多少处没有列出。
- 要改到宏定义体，或有旧名留在宏定义体里要手工改时，先询问，写明数量和第一处（`Rename changes 1 macro body (def.vh:6)`、`1 place in a macro (def.vh:9) must be changed by hand`；不能确定是否影响编译时写 `may need a change by hand`）。按 `y` 继续，回车取消，取消时不改任何文件。留下的旧名没有手工改掉之前，工程可能编译不过。

服务端忙时最多等 30 秒，超时会报错，文件不变。

**接口变更示例**　修改 FIFO 后、保存前运行 `:cvimpact FIFO`，可对照磁盘版本查看端口增删、方向、实际位宽和参数变化。若要跨保存比较，修改前先运行 `:cvimpact! FIFO`。该基线按工程和模块保存到 Vim 退出，再次加 `!` 会用当前完整结果替换它。没有基线且文件已保存时，只检查当前连接，无法还原历史变化。在编辑器里改了头文件（宏、参数）但没保存时，按编辑器里的内容计算。

报告列出缺失、失效、位置错配和位宽冲突等问题。用 `:ll 1` 跳到第一处，`:lnext` / `:lprev` 切换，`:lclose` 关闭。已消失的实例路径只计数。出现 `[partial]` 时结果不完整，请先检查工程诊断。例化处还连着已删除的端口不算不完整。`[partial]` 后面写出原因：第一处设计错误的文件和行号，或实例太多。实例数不再限于 5 万。

端口接到没有声明的名字时，工具会隐式生成 1 位线网。端口本身是 1 位时列为 `IMPLICIT NET`，不计入受影响的实例数；端口更宽时列为 `WIDTH MISMATCH` 并注明 `implicit net`。interface 端口没有连接时列为 `UNCONNECTED INTERFACE`。命令只读，使用当前窗口的位置列表，保留工程 quickfix。

**批量更新例化**　运行 `:cvimpact FIFO` 后，在报告或源窗口执行 `:cvupdate`。也可直接执行 `:cvupdate FIFO`。省略模块名时：在影响报告窗口里，或光标停在报告列出的某一行（例如从报告跳转过去）时，更新报告里的模块；其他位置更新光标所在模块。工程里有错误也能更新：父模块的参数或 generate 条件有未定义的名字、缺少 include 文件或文件表里的文件、用到没有定义的宏时，受影响的例化按源码文本更新，预览注明是哪个错误。只有例化语句本身有语法错误、端口列表里有未知宏，或模块名落在解析不了的文本里时才拒绝，此时任何文件都不变。选 `[w] Wires` 时新输出各声明一根线网，名字见下面第 2 条；父模块已经在用这个端口名而没有声明它时，直接连到这个名字，预览提示用 `:cvautowire` 补声明。端口或参数列表里有 `` `ifdef `` 或 `translate_off` 区段时，改后的逗号在每个分支里、保留和去掉区段时都要正确，新端口写在它们外面；找不到这样的位置，或某个例化因其他原因不能更新时，只跳过这个例化，预览和最后的提示写明路径和原因，其余照常更新。端口在模块里位于 `` `ifdef `` 之下、而例化不在同样的条件下时，只提示、不改：宏关着时已有的连接留着，不算失效；宏开着时缺的端口不写。预览写明是哪个宏，以及用 AutoInst 补（带 `` `ifdef ``）还是手工改。参数一样，写在 `#(…)` 里或模块体里都算。模块自己的文件总会定义的宏不算条件：一定有的端口照写，一定没有的算失效。条件写在端口表用到的宏或 `` `include `` 文件里时也会查，提示写 `may have it under …, from a macro or an `include`；工程里找不到这个宏或文件时，对不上的连接都留着，提示写 `under a condition in `名字`，请自己看一眼。按位置连接的例化不会自动更新：在端口列表中间加端口会让它们的连接错位，预览和最后的提示会列出数量和位置，需要手工改。

1. 按实例路径多选，选 Preview selection 预览。Select all 全选。共享同一语句的多条展开路径只编辑一次，预览列出额外路径；它们属于父模块的多个例化时应用前还要单独确认，只是同一个 generate 循环时不再问。
2. 默认以 `.port()` 补缺失端口。`w` 可为简单输出新建 wire，保留 signed，位宽优先用父模块的参数写（`wire [DATA_W-1:0] u_a_dout;`），写不成参数时用数字并在预览里注明 `fixed width`。interface 端口不自动补。两个同组简单连接的前缀一致时沿用该前缀，否则用 `[autoinst] output` 写的名字，没有写时用小写实例名加端口名，实例名的 `i_` 和其后端口名的 `_o` 不带（`i_timer` 的 `expired_o` 得到 `timer_expired`）。新连线写在最后一个连接之后，新 wire 写在例化上方的注释之上。遇到重名、非直接实例或共享位宽不一致，保留空接。新输入需人工接入。
3. `d` 切换逐文件差异，`p` 翻页，`i` 重选实例，`y` 应用，`Esc` 取消。失效的具名端口和参数映射转成 `CV stale` 注释，空接 `.p ()` 直接删去。原表达式、显式空接、注释和未选语句保留。应用后先报告更新了几个实例；模块自己的文件还没保存时提示 `is not saved yet`，此时影响列表和磁盘上的旧文件比较，保存后再看才归零。用 `:cvundo` 整批撤销。

只修复当前工程中的具名映射。已有声明、位宽和方向变化需人工复核。连接表里有宏时（如 `` `UNUSED_PIN (size)``），新端口加在直接写出的连接旁边。参数按位置给出（`#(P)`）时只补端口，参数保持原样。写了 `.*` 的例化：父模块里有与新端口同名的信号时 `.*` 已经接上，不改，预览写出这样的例化个数；没有时把新端口写在 `.*` 旁边（`.*, .p()`），已经不存在的端口照常注释掉。位置连接、实例数组、同一语句多个实例、整条由宏写出或全部连接来自宏的例化不能更新，提示会逐条写出文件、行号、实例名和原因。同一个宏写出的例化合成一条，写明宏的位置、名字和例化数，请改宏本身。已在条件分支或注释中出现的端口不会重复添加，仍可能留在影响报告里。无法安全处理分隔符时停止写入。设计里有编译错误时，只有可能隐藏或改变该模块例化的错误才会停止写入，并给出文件和行号：通向这些例化的模块里的参数、生成条件、例化参数（端口位宽不算），包和 interface，这些文件里的语法错误，以及达到遍历上限。其他错误（缺少厂商单元、没人例化的模块、被更新模块自身、端口位宽、连线和过程块里的错误）不影响更新，预览第一行写出个数和第一处（`note: 2 error(s) in the design, …`）。候选修改自己带来新错误时也停止写入。

没有展开的例化按源文本更新：没人例化的库模块、参数没有默认值或默认值非法的顶层（没有写 `[design].top` 时），以及除此之外再没有别的例化时处于关闭的 generate 分支里或 `[design].top` 之外的例化。预览注明 `note: N instance(s) taken from the text, not elaborated: …`，这些例化的输出只留空接。已有正在使用的例化时，关闭的 generate 分支、`` `ifdef `` 关掉的文本和 `[design].top` 之外的例化不改，预览逐条写出位置和原因（`note: not updated, …`，最多 10 条，其余给出个数）；`` `ifdef `` 关掉的文本始终不改。没有可更新的内容时，提示说明是没有例化、端口都已齐全，还是上述原因；模块里关着的 `` `ifdef `` 分支有端口没有连接时也写明。`req.flush` 这类结构体成员不算端口 `flush` 的连接。应用前用当前宏配置在内存中重新展开候选修改。

**浏览诊断**　在 Cavim 的 quickfix 窗口按 `p` 查看源码和完整消息，再按一次关闭。焦点留在列表，回车或双击跳到源码（层次树和收藏列表也可以双击）。路径失效或行号越界时仍可读原文，回车会提示原因。按 `q` 关闭列表（所有 quickfix 和 location 窗口都一样）。按 `s` 切换来源和报告，`f` 选类别或工具规则，`e` 选严重性。两项筛选取交集，`All` 取消单项，`F` 清空本报告的筛选。SpyGlass 默认隐藏 Info，需先开启 `eda.spyglass_show_info` 并重读报告。

预览优先显示当前缓冲区，`unsaved buffer` 表示有未保存的修改。VCS 和 SpyGlass 有运行记录时会比较整个文件与启动前记录的 SHA-256。`differs from run input` 表示内容有变化，行号仍取自报告。GBK 或带 BOM 的文件按写盘后的字节比较，没改过就不会误报。无参数 `:vcslog`、`:spyglasslog` 可恢复最近一次运行的记录。手动指定外部文件或缺少记录时显示 `run version unknown`。

**追踪示例**　把光标放到 `result_data` 上运行 `:cvcone`，或输入 `:cvcone CHIP_TOP.result_data[5]`。从展开树跳入模块会沿用该实例。在树窗口里也可以输入完整路径追踪，列表属于源码窗口。直接打开重复例化的模块时可选择路径。结果使用当前窗口的位置列表，回车跳转，`:lnext` / `:lprev` 前后移动，`:lclose` 关闭。工程 quickfix 保持不变。

追踪读取服务端已同步的未保存内容。`[REG]` 表示时序边界，`[seen]` 表示环路或路径汇合，`[candidate]` 表示复杂表达式或控制依赖，不一定真的相关。先列输入方向的行（`IN`），再列输出方向（`OUT`）；前者超过十行时，标题和消息写明从第几行起是 `OUT`（`OUT from row 40`，用 `:40ll` 直接跳到那一行）。`case (1'b1)` 的选择信号写在分支上，同样算控制依赖。老写法 `always @(...)` 里没有在每个分支都赋值的信号是锁存器，也标 `[REG]`；写了 `full_case` 或 `unique`/`priority` 的 `case` 不算。没有源码的模块（SRAM 宏、厂商单元）按连接列出，写明 `module XXX not found`；方向未知，没有其他驱动时才当作驱动。`[partial]` 表示经过的实例有展开错误、缺少模块，或达到追踪上限（向前、向后各 4,096 条边，提示会说明截断了哪一侧）。结构体成员和数组元素只列出涉及它的赋值，两侧的成员名写在后面（`x.data <- y.data  assign to .uuid from .uuid`）。各行共同的上级实例路径超过 40 个字符时只写在标题里（`names below backend_slice`），行内是其下的相对路径。向量成员的位选按整个成员追踪；下标是信号时列出所有可能的元素。拼接里固定为常量的位列为 `<- constant 4'b0`；没有驱动的位报告 `no matching edges`；下标超出声明范围时报错并给出范围。几个嵌套条件用 `&&` 连接，含 `||` 或 `?:` 的条件加括号。门级原语、任务和函数的输出参数视为依赖全部输入；其内部以及任意动态下标无法保证精确到位。

**条件编译**　保存 `cavim.toml` 或（嵌套的）文件表可更新宏配置。`[design].define` 优先于文件表的同名 `+define+`，文件表里同名定义取首次出现的值。源码及已同步头文件的修改不必先保存。宏展开按预处理后的 token 显示，空格可能和源码不同。嵌套实参宏可以查看定义，请在外层宏名上查看最终展开。

**文件名和编码**　工程路径和文件名可以含中文、空格和 `+ ( ) @ # %` 等字符，也可以经符号链接打开。`:saveas`、`:file`、新建缓冲区首次 `:w 文件名` 之后，诊断和命令立即对应新文件名。没有打开的文件由服务端按 Vim 的 `fileencodings` 依次尝试解码（支持 `ucs-bom`、`utf-8`、`gb18030` / `gbk` / `cp936`、`latin1`，其他名称跳过），重命名、引用、Connect、CvUpdate 和撤销在 GBK 工程里的位置与内容和 Vim 中一致，保存仍用文件原来的编码。离线包已设好 `fileencodings`。自己的 `~/.vimrc` 若改了它，GBK 工程要保留 `gb18030`，并放在 `latin1` 之前。服务端启动时读取这个选项，之后再改需重启服务端（`:LspServer restart`）。命令行工具 `cavim-fmt` / `cavim-lint` 不转换编码，列号按文件字节计。

AutoWire、Connect、Interface 等操作在写入前检查整组编辑。若会改动非活动块，或无法核实条件文件的当前文本，则整组停止。`:cvinst` 和补全展开也先检查插入点。原有代码动作删除条件指令时仍需单独确认。保存时的自动修改若会删除条件指令，则放弃该修改、照原样保存并提示。显式 `:cvformat` 继续格式化整个选定范围。

配置（`g:cavim` 字典，可在 vimrc 里设置，或调 `cavim#config_set({...})`）。`eda.*` 里跟工程有关的几项建议写在工程的 `cavim.toml`，见[工程的 EDA 选项](#工程的-eda-选项)：

| 键 | 默认 | 说明 |
|---|---|---|
| `lsp_path` | 自动查找 | `lazyverilog-lsp` 路径 |
| `lsp_args` | `[]` | 服务端参数 |
| `filetypes` | `['systemverilog','verilog']` | 接入的文件类型 |
| `extensions` | `['sv','svh','v','vh']` | 算作工程 RTL 源文件的扩展名：`:cvlintall` 数源文件个数、EDA 工具和 lint 基线检查有没有未保存的文件时用。语言服务和 filelist 不受它影响 |
| `mappings` | `1` | 是否设置缓冲区默认映射 |
| `clock_domains` | `{}` | 用完整展开路径指定接口时钟域，如 `{'TOP.U_A.out': 'pixel', 'TOP.U_B.in': 'core'}`，优先于时钟连线推断 |
| `lowercase_commands` | `1` | 命令用小写输入和补全（接管 `:` 命令行的 `<Tab>`/`<S-Tab>`/`<CR>`） |
| `backspace_key` | `1` | 退格键总能删字：`.vimrc` 里的 `backspace` 缺 `indent`/`eol`/`start`（如 `set backspace=1`）时补全。打开第一个 Verilog 文件时执行，`:cvinfo` 的 `backspace` 行显示当前状态；`0` 不改 |
| `quiet_others` | `1` | `~/.vim` 里别的补全、检查、自动括号插件在 Verilog 文件里让位给 Cavim，见[和自己的 Vim 插件一起用](#和自己的-vim-插件一起用)；`0` 不动它们 |
| `comment_continue` | `0` | `0`：在 `//` 注释行按回车或 `o`，下一行不自动带 `//`；`1`：沿用 Vim 的 `formatoptions`（自动续注释） |
| `auto_complete` | `1` | `1`：打字时自动弹出补全菜单，`<Down>` / `Ctrl-N` 选中（`Ctrl-Space` 选中第一项）后按回车或 `Ctrl-Y` 确认，没有选中时回车照常换行，`Ctrl-E` 关掉菜单，继续输入时再出现；`0`：不自动弹，要用时按 `Ctrl-Space`（或 `Ctrl-X Ctrl-O`；自己映射过的键不动），第一项已选中，回车确认 |
| `inst_complete` | `1` | 模块体里单独一行补全出的模块名直接展开成完整例化（AutoInst），光标停在实例名；`0` 只插入模块名 |
| `inst_name` | `'U_{MODULE}'` | 补全展开和 `:cvinst` 不给实例名时的默认实例名：`{MODULE}` 为大写模块名，`{module}` 原样。不设时，默认名不合工程 toml 的 `instance_pattern` 就改用 `i_{module}` 或 `u_{module}`；设了就总是用它 |
| `inlay_hints` | `1` | 启动时打开 yegappan/lsp 的 inlay hints；修改后立即刷新。0 时不请求 |
| `inactive_highlight` | `1` | 使用 `CavimInactive` 灰显非活动代码。设为 `0` 只关闭灰显，保留编辑保护 |
| `diag_virtual_text` | `0` | `0`：代码后面不加文字，光标走到有标记的行、或在该行按 `Esc` 离开插入模式时，在底部命令行显示该行最严重的一条，其余记作 `(+N)`，命令的结果不会被它盖掉；`1`：显示在每行行尾，超出窗口截断不折行 |
| `autowrite_workspace_edits` | `1` | 跨文件编辑后自动写回涉及的文件。一次编辑要么全部写回，要么全部留在缓冲区：只要其中有当前文件或窗口中显示的文件，所有文件都只改缓冲区，用 `:wall` 一起保存，不保存退出时磁盘上不会留下半套改动。其中有只读文件时整次不改，并列出该文件。`:cvconnectgroup`、`:cvconnectexport` 和 `:cvupdate` 同样遵循此设置。要改的文件没有在这里打开，而另一个正在运行的 Vim 开着它时（按交换文件判断），先列出文件名、进程号和那边有没有未保存的修改并询问，默认取消。写到一半失败（磁盘满、超出配额）时，失败的文件在磁盘上保持原样，改动留在缓冲区并报出文件名，其余文件已写好，`:cvundo` 可以整次撤销。`:cvimpact` 始终只读 |
| `favorites_dir` | `''` | `:cvfav` 收藏存放目录，空则 `$XDG_DATA_HOME`（默认 `~/.local/share`）`/cavim/favorites` |
| `lint_baseline_dir` | `''` | 基线存储目录，默认 `$XDG_DATA_HOME/cavim/lint`，未设置 XDG 时放在 `~/.local/share` 下 |
| `qf_context` | `3` | quickfix 按 `p` 预览时，目标行上、下各显示多少行源码（0–50） |
| `lint_all_confirm_files` | `2000` | 工程（`cavim.toml` 所在目录，否则版本库根）的源文件超过这个数时 `:cvlintall` 先确认；`0` 不确认 |
| `rtltree.align` | `0` | 树默认对齐 |
| `rtltree.depth` | `1` | 大树首次显示的子层数，`1` 为根及直接子实例。`0` 关闭分层和分页，完整加载可能耗时很长。无论多大，一次最多 200,000 行，其余显示为 `[+N]`，可继续展开。要用离线包里的服务端 |
| `rtltree.path` | `project` | `project`（相对工程根，即 `cavim.toml` 所在目录；工程外显示 `~/…` 或完整路径）、`cwd`、`tail`、`absolute` |
| `rtltree.show_instance_name` / `show_file` | 服务端配置 | 覆盖 `cavim.toml` 的 `[rtltree]`。展开树始终显示实例名和下标 |
| `folding` | `1` | 用服务端折叠范围（打开时全部展开，`zM`/`za`/`zo` 照常用；`foldmethod` 显示为 `manual`，编辑时不重算） |
| `root_markers` | `['.git','.hg','.svn']` | 无 `cavim.toml` 时，以缓冲区所在仓库根为隐式项目（家目录及其上级不算） |
| `implicit_project` | `'auto'` | 传给服务端：`auto` / `workspace` / `off` |
| `implicit_project_exclude` | `[]` | 隐式项目里跳过的目录（相对仓库根的 glob） |
| `eda.filelist` | 空 | EDA 工具用的 `.f`；空则取 `cavim.toml` 的 `[design] vcode`（`define` 也会带上） |
| `eda.filelist_flag` | `'-F'` | `-F`：`.f` 内相对路径相对 `.f` 本身（与服务端一致）；`-f`：相对项目根 |
| `eda.top` | 空 | 顶层模块（VCS `-top`、SpyGlass `top`、Verdi `-top`）。空则 VCS 和 Verdi 自动识别（设计之上通常还有 testbench），SpyGlass 用 `[design].top`，这样文件表里的 testbench 不参与综合和检查。对所有工程生效，单个工程写在它的 `[eda]`。只接受模块名、`库.单元`，或用空格、逗号、`+` 隔开的几个；含其他字符时工具不启动，并提示原因 |
| `eda.workdir` | `<项目根>/.cache/lazyverilog/eda` | 工具输出目录。每次 VCS / SpyGlass 运行单独一个目录 `<工具>/runs/<运行号>/`：`run.json`（开始结束时间、配置、命令、各文件 mtime/大小/sha256、退出码、状态）、`stdout.log`、工具自己的日志或报告；quickfix 标题带运行号。本次没生成日志时只显示本次的输出，不会读旧日志；VCS 失败但日志里没有 `Error-[...]` 时（C 模型编译不过、链接失败），列出 gcc 和链接器的报错以及日志最后 30 行；取不到 license 时第一行就写原因（VCS 只打印在屏幕输出里，不进日志）；日志说设计没有变化、没有重新编译时，给一条提醒，`:vcs` 自己每次都重新编译；超过 40 列的路径在 quickfix 里只显示末尾几级；工具退出码不为 0 时摘要带 `(exit N)`；弹窗（fzf 等）开着时运行结束，quickfix 等弹窗关闭后再打开；启动失败也会替换旧列表；停止后重跑，旧运行的结果不再显示。旧运行目录不自动删除 |
| `eda.vcs` | `'vcs'` | VCS 的程序名或完整路径。工具不在 `PATH` 里、或用自己的包装脚本时改它 |
| `eda.vcs_args` | `['-full64','-sverilog','+lint=all,noNS','-timescale=1ns/1ps']` | VCS 参数；`-timescale` 只作用于没有 `` `timescale `` 的文件，让 RTL 里的 `#DLY`（0.1）为 100 ps，并避免与带 `` `timescale `` 的 tb 混编时报 `ITSFM` |
| `eda.spyglass` | `'spyglass'` | SpyGlass 的程序名或完整路径 |
| `eda.spyglass_goal` / `eda.spyglass_prj` | `'lint/lint_rtl'` / `[]` | 默认 goal；追加到生成的 prj 的行（waiver、sgdc 等）；这里写了某一类文件时，工程根目录下同类的 `*.sgdc` 或 `*.awl` 不再自动读入 |
| `eda.spyglass_mthresh` | `65536` | SpyGlass 的 `mthresh`：超过这么多位的存储器按黑盒处理，不检查。SpyGlass 自己的默认值是 4096，存几百位宽 flit 的 FIFO 就会变成黑盒（`SYNTH_5273`）。只用于 lint 类 goal，CDC/RDC 用它会慢很多倍，仍按 SpyGlass 的默认值。`0` 不设；`eda.spyglass_prj` 里写了 `set_option mthresh` 时以那里为准 |
| `eda.spyglass_show_info` | `0` | quickfix 里列出 SpyGlass 的 Info 级消息（不列时摘要仍计数） |
| `eda.wave_scope` | `{}` | 单信号、整组、选区和状态机共用。将 RTL 顶层名映射到 FSDB 的绝对作用域，如 `{'TOP': '/tb/dut'}`。默认 `TOP` 对应 `/TOP`。写了映射的顶层（没写时是 `[design].top`）也决定选实例时列哪些 |
| `eda.verdi` | `'verdi'` | Verdi 的程序名或完整路径 |
| `eda.verdi_args` / `eda.verdi_editor` | `['-sv','-nologo']` / 当前 Vim | Verdi 参数；Verdi 回跳时调用的编辑器（默认经 `verdi/<Vim 服务名>/cv-edit.sh`（工程路径含空格或 shell 特殊字符时放在 `~/.local/share/cavim/verdi/`）打开文件后把 gvim 提到前台并取得键盘焦点，最小化或在别的工作区时也会切过去，需要系统自带的 Python 2 或 3；自设编辑器则不提） |
| `eda.save_before_run` | `'ask'` | VCS / SpyGlass / Verdi 运行前，本工程（filelist 里的文件、`+incdir` 目录、toml 和 `.f`）有未保存的缓冲区（含不在窗口里的）时：`'ask'` 列出 top、filelist、配置和这些文件，选“保存后运行 / 按磁盘版本运行 / 取消”；`'save'` 直接保存；`'disk'` 不保存直接按磁盘运行。保存失败不启动；其他工程的缓冲区不保存 |
| `eda.open_quickfix` | `1` | 结果出来后打开 quickfix 窗口 |
| `eda.detail_popup` | `1` | quickfix 里 VCS 消息只留代号、标题和关键句；光标所在条的完整原文显示在窗口上方的弹窗里（`:CvEdaDetail` 随时查看当前条） |
| `extras.enable` | `1` | 加载附带插件（`docs/EXTRAS.md`）。`extras`、`rtltree`、`eda` 是字典；写成别的值时提示一次并用默认值，`'extras': 0` 按关闭处理 |
| `extras.disable` | `[]` | 不加载的附带插件名，如 `['vim-signify']` |
| `extras.mappings` | `1` | 附带插件的按键（`ga`、`<Leader>m`、`<C-p>`、`<C-j>`…）；0 时连插件自带的 `gc`、`ys`、`]c`、`%` 也不设。用户先映射过的键始终保留 |
| `extras.signify_max_bytes` | `2000000` | 超过此大小的文件不显示 VCS 改动标记 |
| `extras.new_file_template` | `1` | 新建 .sv/.v/.svh/.vh 时填模板，按文件名选种类：`x_pkg.sv`、`x_if.sv`、`tb_x.sv` / `x_tb.sv`，其余是 RTL 模块；0 关闭（`:cvnew` 仍用自带模板）；模板打开后停在第一个可填的字段上（Select 模式，直接打字就替换它），`<Tab>` 到下一个，要输入 `:` 命令先按 `<Esc>`，屏幕下方有提示；字符串为模板目录（文件名 `newfile.<扩展名>`、`top.sv`、`tb.sv`、`pkg.sv`、`if.sv` 等，同 `templates/`） |
| `extras.author` | `''` | 新文件头的作者，空则用 `$USER` |
| `extras.banner_width` | `80` | `// ---- 标题 ---` 横幅离开插入模式时补齐到的列数；0 不补 |
| `auto_confirm` | `0` | 测试用，只跳过预览确认。AutoFF 仍需选择有歧义的配对和状态复位值 |
| `test_inputs` / `test_selects` / `test_confirms` | 无 | 测试用：脚本化输入、选择、确认队列 |

### 格式、AutoInst、AutoFF 选项

写在工程根目录的 `cavim.toml`，保存后下一次 `:cvformat` 就生效。"默认"是没写这一行时的值，"模板"是 `:cvprojectnew` 写入的值（空着表示模板没写；缩进、`end else` 等几项按工程现有代码测得时以文件里的为准）。段名写成 `[format.instance]` 这样，一段只能写一次。

| 选项 | 默认 | 模板 | 作用 |
|---|---|---|---|
| **`[format]`** | | | |
| `indent_size` | `2` | `4` | 每级缩进的空格数，打字缩进也用它 |
| `default_indent_level_inside_outmost_block` | `1` | `0` | `module` 等最外层的内容缩进一级；`0` 顶格 |
| `outmost_block_units` | `"all"` | `"module"` | 上一项为 `0` 时对谁生效：`"all"` 包括 class、interface、package，`"module"` 只有 module 和 program |
| `column_limit` | `0` | `100` | 一行最宽多少列，超过时调用、参数表折行；`0` 不限 |
| `wrap_long_expressions` | `false` | `true` | 过长的表达式在运算符前折行（要有 `column_limit`） |
| `keep_breaks_past_limit` | `false` | `true` | 分行写的拼接、条件、敏感列表、`case` 标签，合并后超宽的保留原来的分行 |
| `multiline_assignment_patterns` | `false` | `true` | 分行写的 `'{...}` 保持一项一行 |
| `keep_blank_lines_in_parens` | `false` | `true` | 保留端口表、连接表里的空行，各组分别对齐 |
| `blank_lines_between_items` | `1` | | 连续空行最多留几行；`0` 全部去掉 |
| `keep_blank_line_count` | `false` | | 连续两行以上的空行保持原来的行数，不缩成上一项的行数 |
| `keep_aligned_tables` | `false` | | 手工排成列的参数表、连接表、`'{...}` 等保持原来的列，只调整缩进 |
| `tab_align` | `false` | | 对齐的列宽取 `indent_size` 的倍数 |
| `align_commented_code` | `false` | | 注释掉的代码随周围的代码对齐 |
| `enable_format_on_save` | `false` | `false` | 保存时格式化整个文件 |
| `format_off_comment_pattern`、`format_on_comment_pattern` | 见右 | | 正则。`// verilog_format: off` 到 `// verilog_format: on` 之间不格式化 |
| `log_path` | `""` | | 格式化的调试日志目录，平时留空 |
| **`[format.statement]`** | | | |
| `wrap_end_else_clauses` | `true` | | `else` 另起一行；`false` 写成 `end else begin` |
| `begin_newline` | `false` | | `begin` 另起一行 |
| `inline_simple_bodies` | `false` | `true` | `always #5 clk = ~clk;` 这类短语句保持一行 |
| `case_item_statement_newline` | `false` | `true` | `case` 标签后的 `if` 等多行语句另起一行 |
| `assertion_else_inline` | `false` | `true` | `assert (...) else $error(...);` 保持一行 |
| `align`、`align_adaptive`、`lhs_min_width` | `false`、`false`、`1` | | 相邻赋值的 `=`、`<=` 对齐；左边最小宽度 |
| **`[format.port_declaration]`** | | | 端口声明 |
| `align`、`align_adaptive` | `false`、`true` | `true`、`false` | 分列对齐；`align_adaptive = true` 时每行只按最小宽度排，长的一行不推动别的行 |
| `section1_min_width` … `section5_min_width` | 各 `12` | `1`、`1`、`1`、`1`、`0` | 各列最小宽度：方向、类型、`[位宽]`、名字、其余 |
| `packed_outlier_width` | `0` | `16` | 比同组其他位宽宽出这么多列的一个，不推动整组的名字；`0` 不区分 |
| **`[format.parameter_declaration]`** | | | |
| `align` | `false` | `true` | `parameter`、`localparam` 的类型、名字、`=` 分列对齐 |
| **`[format.var_declaration]`** | | | 信号声明 |
| `align`、`align_adaptive` | `false`、`false` | `true`、`false` | 同端口。`align = true` 时 `;` 在同一列（`section4_min_width = -1` 时不是） |
| `section1_min_width` … `section4_min_width` | `0`、`30`、`30`、`0` | 各 `1` | 各列最小宽度：类型、`[位宽]`、名字、`= 初值`；第四项为 `0` 时最长的名字后直接跟 `;`，为 `-1` 时每行的 `;` 都紧跟代码，不排成列 |
| **`[format.instance]`** | | | 例化 |
| `align`、`align_adaptive` | `false`、`false` | `true`、`false` | `.端口 (信号)` 的括号对齐 |
| `instance_port_name_width`、`instance_port_between_paren_width` | `1`、`0` | `0`、`0` | `.` 到 `(`、`(` 到 `)` 的最小宽度 |
| `instance_parameter_name_width`、`instance_parameter_between_paren_width` | `1`、`0` | | 同上，用于 `#(...)` |
| `space_inside_paren` | `false` | | 写成 `.clk ( clk )` |
| `port_indent_level` | `1` | | 端口行相对例化行的缩进级数 |
| `parameter_layout` | `"block"` | | `#(...)` 折行时缩进一级；`"hanging"` 对齐到第一个参数 |
| **`[format.function_call]`** | | | 函数、任务调用 |
| `break_policy` | `"auto"` | | 何时一个参数一行：`"never"`、`"always"`，`"auto"` 是超过 `column_limit` 或 `arg_count` 时 |
| `arg_count` | `-1` | | 参数达到这个数就折行；`-1` 不看个数 |
| `layout` | `"block"` | | 折行后缩进一级；`"hanging"` 对齐到括号 |
| `space_before_paren`、`space_inside_paren` | `false`、`false` | | 括号前、括号内的空格 |
| **`[format.function_declaration]`** | | | |
| `layout`、`space_before_paren` | `"block"`、`false` | | 函数、任务声明的参数表，含义同上 |
| **`[format.module]`** | | | |
| `parameter_layout` | `"block"` | | 模块头 `#(...)` 的排法，同 `[format.instance]` |
| `space_before_port_paren` | `false` | | 模块头里参数表和端口表之间写成 `) (`；`false` 写成 `)(`。没有参数的模块也一样：`module x (` 或 `module x(` |
| `non_ansi_port_per_line_enabled`、`non_ansi_port_per_line` | `false`、`1` | | 旧式端口表（只有名字）每行几个 |
| `non_ansi_port_max_line_length_enabled`、`non_ansi_port_max_line_length` | `false`、`80` | | 旧式端口表每行多宽 |
| **`[format.enum_declaration]`** | | | |
| `align`、`align_adaptive`、`enum_name_min_width`、`enum_value_min_width` | `false`、`false`、`1`、`0` | | 枚举成员的名字和值对齐 |
| **`[format.modport]`** | | | |
| `align`、`align_adaptive`、`direction_min_width`、`signal_min_width` | `false`、`false`、`1`、`0` | | `modport` 的方向和信号对齐 |
| **`[format.spacing]`** | | | 取值 `"none"`、`"before"`、`"after"`、`"both"` 或 `true` / `false` |
| `binary_operator_spacing`、`assignment_operator_spacing` | `"both"`、`"both"` | | `a + b`、`a = b` 两边的空格 |
| `dimension_binary_operator_spacing`、`range_colon_spacing`、`indexed_part_select_spacing` | `"none"`、`"none"`、`"both"` | | `[]` 里的 `W-1`、`7:0`、`i +: 8` |
| `space_inside_dimension_brackets`、`space_inside_parens`、`space_inside_event_control_parens` | 都是 `false` | | `[ 7:0 ]`、`( a )`、`@( posedge clk )` |
| `control_keyword_space` | `true` | | `if (` 中间的空格 |
| `procedural_event_control_at_spacing` | `"before"` | | `always @(...)` 里 `@` 两边 |
| `semicolon_spacing` | `"after"` | | `for (...; ...; ...)` 里的分号 |
| `pattern_colon_spacing` | `"both"` | | `'{Width : 32}` 里的冒号；`"after"` 写成 `Width: 32` |
| `block_name_colon_spacing` | `"after"` | | 块名前的冒号 `begin: gen_x`；`"both"` 写成 `begin : gen_x` |
| **`[format.macros]`** | | | 告诉格式化自己的宏是什么，值是名字列表，在内置的 UVM 宏之外追加 |
| `statement_like`、`declaration_like` | UVM 宏 | | 整条语句、声明，后面换行 |
| `block_begin_like`、`block_end_like` | UVM 宏 | | 开始、结束一层缩进 |
| `object_like_expr`、`function_like_expr` | `[]` | | 代表一个值，不带、带参数 |
| `control_flow_like`、`statement_terminator_like` | `[]` | | 像 `if` 一样用的宏；代表分号的宏 |
| `whitespace_sensitive` | `[]` | | 括号里的内容一个字符都不动 |
| **`[autoinst]`** | | | |
| `input`、`output`、`inout` | `"{port}"` | | 新连接的信号名，可用 `{port}`、`{inst}`、`{inst_short}`（去掉 `U_`，小写）、`{module}`，如 `output = "{inst_short}_{port}"` |
| `parameters` | `"keep"` | `"all"` | `"all"` 列出模块的全部参数，已写的值不变；`"keep"` 保持 `#(...)` 原样 |
| **`[autoff]`** | | | |
| `register_pattern` | `"^r_"` | | 正则。同一条声明的两个信号里，符合的是寄存器，另一个是它的下一值。没有设置时，`x_d` / `x_q` 也是一对，不用写 `"_q$"`；设了别的正则就只按它找。`x` / `nxt_x`、`cur_st` / `nxt_st` 总是认识 |

### 工程的 EDA 选项

跟工程有关的工具选项写在 `cavim.toml` 的 `[eda]` 段，随工程走，`~/.vimrc` 不用改：

```toml
[eda]
top = "tb_top"
vcs_args = ["-full64", "-sverilog", "+lint=all,noNS", "-timescale=1ns/1ps", "+incdir+$VIP_HOME/include"]
spyglass_goal = "lint/lint_rtl"

[eda.wave_scope]
chip_top = "/tb_top/U_DUT"
```

| 键 | 说明 |
|---|---|
| `top` | VCS、Verdi 的 `-top`，不写时它们自动识别。SpyGlass 查的是设计，先用 `[design]` 的 `top`，没写时才用这里的 |
| `workdir` | 工具输出目录，相对路径从 toml 所在目录算 |
| `vcs_args` / `verdi_args` | 参数，整个替换默认的几项 |
| `spyglass_goal` / `spyglass_prj` / `spyglass_mthresh` | 默认 goal、追加到 prj 的行、存储器位数上限 |
| `[eda.wave_scope]` | RTL 顶层在波形里的位置，每行一个顶层 |

- 含义和默认值同上面选项表里的 `eda.*`。两处都写时用 toml 的；`wave_scope` 按顶层合并。
- 字符串数组和 `workdir` 里的 `$NAME`、`${NAME}` 取环境变量，没设的原样保留。
- 打开工程里的文件不会运行任何东西。但 `[eda]` 里的参数会交给工具，`spyglass_prj` 的行就是 SpyGlass 的 Tcl：和 Makefile 一样，只在信得过的工程里运行 `:vcs`、`:spyglass`、`:verdi`。
- 选中的 `[profile.NAME]` 写了 `top` 时用它，优先于 `[eda]` 的 `top`。
- 键名写错或类型不对时，和 toml 的其他错误一起提示。
- 弹窗、是否自动打开列表、运行前是否询问保存（`open_quickfix`、`detail_popup`、`save_before_run`、`spyglass_show_info`、`verdi_editor`）是个人习惯，仍在 `g:cavim` 里设。工具用另一份文件表时写 `[profile.NAME]` 的 `vcode`，路径相对运行目录时写 `run_dir`。

### 将信号加入 Verdi 波形

1. 在 RTL 工程里执行 `:verdi -ssf sim/wave.fsdb`。若 Verdi 已通过插件启动，再执行一次会在 nWave 里换开这份 FSDB。相对路径依次按 Vim 当前目录、工程根、Verdi 的运行目录去找，可以写 `~` 和 `$VAR`，找不到时立即提示。切换工程时先 `:verdiclose` 再启动，不用等旧的退出，`:verdi` 会等。
2. 如果 RTL 顶层 `TOP` 在测试平台中的实例是 `tb.dut`，在 `cavim.toml` 里写 `[eda.wave_scope]`，下一行 `TOP = "/tb/dut"`，保存后生效。只替换顶层，保留后面的大小写、生成块和数组下标。
3. 光标放在信号名上执行 `:cvwave`，也可输入 `:cvwave data`。从 `:cvtreeelab` 跳入源码会沿用该窗口的实例。直接打开复用模块时从展开后的路径中选择，成功后记住选择。这个模块所在的层次缺了东西时（比如 IO 单元不在文件表里），列表标题写明原因，只有一个实例也会问；与它无关的模块展开失败没有影响。要指定其他实例，用 `:cvwave TOP.lanes[2].U_LEAF.data[3]`。
   - 文件表里还有没被仿真的模块时，在 `cavim.toml` 写 `[design] top = "TOP"`，列表里就只剩真正在波形里的实例。
   - 光标在结构体成员上加该成员（`bus.key[1].q` 停在 `key` 上是 `bus.key[1]`，停在 `bus` 上是整个结构体）。在多次展开的生成块里会问是哪一次。
   - 波形里要有结构体和数组，转储时要写选项：`$fsdbDumpvars(0, tb, "+struct", "+packedmda");`（`:cvnew tb` 的模板已写好）。`"+all"` 还会转储存储器，文件会大很多。
4. 核对消息中的完整波形路径和数据库。工具检查活动 nWave 的作用域、信号及数值下标。作用域不匹配、信号未转储或位号越界时停止，不按同名后缀猜测。仅支持普通标识符及常量位选、范围选择，不求值动态下标。检查不到 FSDB 是否来自当前 RTL 版本，请自行核对仿真批次。

**批量加入**（要用离线包里的服务端）

- `:cvwavegroup wr` 读取当前实例声明的端口信号、线网和变量，包括有效生成块里的（循环生成的每一次都加），区分大小写。`wr_valid` 和 `wr_data` 会加入，`wrong` 和子模块内部信号会跳过。多级前缀可用 `:cvwavegroup axi_mst`。
- 在同一模块内用 `v`、`V` 或 `Ctrl-V` 选中代码，输入 `:cvwave`，保留 Vim 自动填入的 `'<,'>`。只选右侧表达式即可排除赋值目标。按引用起点所在字节判断是否选中，忽略注释、字符串和具名连接的形参。保留简单常量位选和范围，动态下标会加入整条总线及索引信号。
- 每批只选一次实例。`U_A.fire ^ U_B.fire ^ U_A.fire` 加入两条波形。已成功的项会保留。若有失败，下方窗口列出路径和原因，按 `q` 关闭。若提示展开不完整，请检查 RTL 诊断，未解析的表达式可能缺失。

**状态机调试**（要用离线包里的服务端）

1. 在目标模块中执行 `:cvwavefsm`。若有多个实例，先确定实例。若同一实例有多个状态机，按列表中的“当前状态 ← 下一状态”选择一组。取消不改变波形。
2. 也可以输入 `:cvwavefsm wr_cur_st`、`:cvwavefsm wr_nxt_st` 或 `:cvwavefsm TOP.U_DMA.read_q` 精确指定。名称区分大小写，找不到时停止。
3. 例如写状态机可一次加入 `wr_clk`、`wr_rst_n`、`wr_cur_st`、`wr_nxt_st`、`wr_valid` 和 `wr_ready`。时钟、复位、使能与转移条件取自相关赋值和控制表达式。只影响普通输出的条件会跳过。未转储项沿用批量失败清单。

两段式状态机要求时序逻辑从下一状态更新当前状态，组合逻辑又引用当前状态。状态寄存器写成例化的触发器单元（`DFF U_ST (.d(st_d), .q(st_q))`，或外面再包一层）同样识别。支持枚举、以当前状态为选择量的 `case`，以及 `cur_st` 或 `*_cur_st` 命名。一段式（单个时序 `always` 里直接写 `st <= RUN`）也识别：至少两次写入常量，写入由 `case (st)` 决定；枚举或 `*_cur_st` 命名的，用 `if (st == IDLE)` 判断也可以。列表里标 `(one process)`，加入时钟、复位、状态和转移条件。算出来的值（`cnt <= cnt + 1`）不算状态机。转移条件若是中间信号，只加入该信号，不递归展开其驱动。

### Verdi 与 gvim 互跳

用真实的 Verdi 在 CentOS 7.9 上测过。

- **gvim → Verdi**：`:verdi` 用工程 filelist 启动 Verdi 并显示光标所在行；Verdi 已开着时只跳转
  （`<leader>vd`）。带波形：`:verdi -ssf sim/wave.fsdb`（其余参数照样传给 Verdi），nTrace 和 nWave
  同时打开。
- **Verdi → gvim**：在 nTrace 源码窗口里按 **`E`**，或菜单 **Source → Edit Source File**，或源码窗口
  标题栏的“Edit File”按钮。由 `:verdi` 启动的 Verdi 用的是插件
  生成的 rc（复制自己的 `~/novas.rc`，编辑器改成这个 gvim），文件在这个 gvim 里打开、跳到那一行，
  gvim 提到最前。自己从命令行启动的 Verdi 不经过这个 rc，
  回跳的是 Verdi 自己设置的编辑器。同一工程开两个 gvim、各自 `:verdi` 时互不影响。
- **控制端口**：`:verdi` 启动的 Verdi 在本机 127.0.0.1 上开一个端口接收命令。每次启动随机生成一个口令，存在
  `<eda.workdir>/verdi/<Vim 服务名>/control.secret`，目录和文件只有你能读；连接时不先给出口令就直接断开，
  同一台服务器上的其他账号不能借它执行命令。工程目录归别人、无法设成只有自己可读时，这些文件（包括 `verdi.log`）
  放在 `~/.local/share/cavim/verdi/` 下，都不行时 `:verdi` 不启动并提示。
- **Verdi 偏好设置**：在 `:verdi` 启动的 Verdi 里改的字体、Tab 宽度、颜色等，退出时由 Verdi 存进
  `~/.local/share/cavim/verdi/novas-<Vim 服务名>.rc`，下次 `:verdi` 从最近保存的一份开始，各工程共用。
  `~/novas.rc` 不会被改写；它的内容有变化后，下次 `:verdi` 重新从它开始。

### `#DLY` 在 EDA 流程里

用真实的 VCS、SpyGlass、DC 测过，各一个版本。

- **编辑时**：随包 toml 开启 `[lint.statement] register_delay`（离线包里的服务端才有这条规则）：
  `always_ff` 和边沿触发的 `always` 里没有 `#DLY` / `#(DLY)` 的 `<=` 报警告；文件里
  `` `timescale `` 的精度把 `DLY` 舍成 0 时（`` `timescale 1ns/1ns `` 配 `DLY = 0.1`）也报。
  延迟参数换了名字时改 `delay_name`。
- 阻塞 / 非阻塞赋值（`blocking_nonblocking_assignments`）和锁存器（`latch_inference_detection`）
  两条规则对 `always_ff`、`always_comb` 和普通的 `always @(posedge …)`、`always @(*)`、`always @(a or b)`
  都检查，与 `no_raw_always` 是否打开无关；`no_raw_always_exclude` 列出的文件（测试平台）里的普通 `always` 不查。

- **VCS**：RTL 不写 `` `timescale ``，时间单位来自 `-timescale=1ns/1ps`（`eda.vcs_args` 默认带上），
  `#DLY` = 100 ps，寄存器在时钟沿后 0.1 ns 变化。不带这个选项时，RTL 与带 `` `timescale `` 的 tb
  一起编译报 `Error-[ITSFM]`，单独编译 RTL 时 `#0.1` 的单位不确定。自己的脚本调 VCS 时同样加上。
- **SpyGlass**（`lint/lint_rtl`）：只报一条 `CheckDelayTimescale-ML`（延迟所在文件没有
  `` `timescale ``）。随包 waiver 是插件目录的 `templates/eda/dly.awl`，复制到工程根目录就会自动读入。要对所有工程生效，在 `~/.vimrc` 里：

  ```vim
  let g:cavim = {'eda': {'spyglass_prj':
        \ ['read_file -type awl ' . globpath(&rtp, 'templates/eda/dly.awl', 0, 1)[0]]}}
  ```

  或在已有的 waiver 文件里加同一行 `waive`。
- **DC**：每个 `<= #DLY` 报 `VER-130`（综合忽略赋值延迟，结果正确）；带 `#(...)` 参数表的模块里
  `parameter DLY` 按 LRM 是 localparam，报 `VER-329`。都是预期的，读 RTL 之前
  `suppress_message {VER-130 VER-329}` 即可。

## 与 Neovim 版的差异

- 浮窗改为 split 窗口加命令行确认（`confirm()`），gvim 里没有 floating window。
- Neovim 的 `willSaveWaitUntil` 由 yegappan/lsp 代为发送：本插件在 `BufWritePre` 里自己发。
- 树、表视图用 `matchaddpos` 高亮；键位与 Neovim 版一致。
- 所有自定义请求以及 `gd`、`gr` 走异步请求加等待循环，不用同步 `rpc()`，避免吞掉诊断通知，也避免丢掉回答。

## 开发

怎么跑测试、编译和打包，见源码仓库的 `docs/BUILD.md`。
功能对照见 `docs/PARITY.md`，协议细节见 `docs/ARCHITECTURE.md`。
