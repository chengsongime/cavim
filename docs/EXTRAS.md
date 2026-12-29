# 附带插件（extras）

离线包除了 Cavim 本身，还带一组 RTL 开发常用的 Vim 插件。全部是纯 Vim script（包内 Vim 没有 Python/Lua），
版本锁定在 `scripts/extras/pins.sh`，由 `scripts/fetch-extras.sh` 取回、打补丁，打包时放进
`vimfiles/pack/cavim/opt/`。加载顺序、预设、映射和 Verilog 专用设置都集中在
`autoload/cavim/extras.vim`，第三方代码本身只通过 `scripts/extras/patches/` 里的补丁修改。

## 清单

| 插件 | 版本 | 用途 | 我们的设置 |
|---|---|---|---|
| Vim 内置 `matchit` | 9.2 | `%` 在 begin/end、module/endmodule、fork/join… 间跳 | `.v` 文件也用 SV 配对（`after/ftplugin/verilog.vim`） |
| Vim 内置 `comment` | 9.2 | `gcc` / `gc{motion}` 注释切换 | 原样 |
| Vim 内置 `cfilter` | 9.2 | `:Cfilter /pat/` 过滤 quickfix（Lint、VCS、SpyGlass 结果） | 原样 |
| Vim 内置 `editorconfig` | 9.2 | 读项目 `.editorconfig` | 原样 |
| vim-easy-align | 2.10.0+ | 临时对齐（注释、赋值、端口连接） | `ga`；Verilog 分隔符 `/`（`//` 注释）、`(`（`.port (sig)`）、`)` |
| vim-mark + ingo-library | 3.4.1 / 1.049 | 多个信号同时用不同颜色高亮，追数据通路 | 自定按键（见下）；ingo-library 只带用到的 23 个模块（原 28k 行） |
| vim-signify | master 2026-10 | 行号栏显示 git/svn/hg/p4 改动 | 只探测这四种；sign 优先级低于 LSP 诊断；>2 MB 文件跳过 |
| vim-surround + vim-repeat | 2.2+ / 1.2+ | 加/改/删包围符号，`.` 重复 | Verilog 缓冲区 `e` = `begin`/`end`，`E` = 带标签 |
| vim-vsnip | master 2025-10 | 代码模板引擎 | 见“代码模板” |
| fzf + fzf.vim + ripgrep | 0.75.0 / master 2026-11 / 16.0.0 | 模糊找文件、全工程搜索 | `:Files` 用 `rg --files`；随包 `etc/ripgreprc`；fzf 子命令用 bash |

## 不带的插件（功能已有）

| 常见插件 | 已由谁提供 |
|---|---|
| verilog-mode AUTO、vlog_inst_gen | Cavim AutoInst / AutoArg / AutoWire / AutoFF |
| ALE、syntastic、verilator lint | LSP 诊断、`:CvLint`、`:Vcs`、`:SpyGlass` |
| tagbar、taglist、ctags | `gd` / `gr`、`:LspDocumentSymbol`、`:CvTree` |
| vim-commentary | Vim 内置 `comment` |
| VisIncr | Vim 内置可视模式 `g Ctrl-A` |
| UltiSnips | 需要 Python；用 vim-vsnip |
| vhda/verilog_systemverilog.vim | 见下“语法与缩进” |

fzf.vim 里依赖别的工具的命令留着但用不上：`:GFiles` / `:Commits`（git）、`:Tags`（ctags）、`:Ag`、`:Snippets`（UltiSnips）。
找符号用 LSP 的 `:LspSymbolSearch`。

## 按键

| 键 | 模式 | 作用 |
|---|---|---|
| `ga{motion}{分隔符}` | 普通/可视 | 对齐，如 `gaip=`、`gaip/`、`gaip(` |
| `<Leader>m` | 普通/可视 | 标记/取消标记光标下单词（或选区） |
| `<Leader>R` | 普通/可视 | 输入正则标记（原默认 `<Leader>r` 会让 `<Leader>rn/rt/rw` 等超时，改到 `R`） |
| `<Leader>n` | 普通 | 清除光标处标记（不在标记上则全部关闭） |
| `*` `#` / `<Leader>*` `<Leader>#` / `<Leader>/` `<Leader>?` | 普通 | 在当前标记 / 任意标记间跳 |
| `]c` `[c` | 普通 | 下/上一处改动（diff 模式下仍是 Vim 原生） |
| `ys{motion}{c}` `cs{a}{b}` `ds{c}` `S{c}` | 普通/可视 | surround；`ySSe` / `V…Se` 包 begin/end |
| `<C-j>` | 插入/选择 | 展开片段或跳到下一字段。展开后按 `u` 只撤销片段，前面打的行保留 |
| `<Tab>` `<S-Tab>` | 插入/选择 | 片段内跳字段；片段名独占一行时（如 `ffar<Tab>`）展开该片段；其余情况照常输入 Tab。换到另一个文件后，上一个文件里没填完的模板自动结束 |
| `<C-p>` | 普通 | `:Files` |
| `<Leader>b` `<Leader>g` `<Leader>G` | 普通 | `:Buffers`、`:RG`（边输边搜）、`:Rg` 光标下单词 |
| `gcc` `gc{motion}` | 普通/可视 | 注释切换 |

所有映射都只在该键没被用户映射过时才设置；插件自带的默认键（`gc`、`ys`/`cs`/`ds`、`]c`/`[c`、`%` 等）也一样：
用户在 vimrc 里先映射过的键，加载后恢复成用户的。`extras.mappings = 0` 关掉全部，包括插件自带的默认键，
`<Plug>` 映射和命令照常可用（`test_extras_maps`）。

`vim-mark` 依赖 `vim-ingo-library`，`fzf.vim` 依赖 `fzf`：库被禁用或缺失时，这两个直接跳过，`:CvInfo` 显示
`skipped (needs …)`，不会留下报 E117 的命令；没加载成功的 `fzf` 也不留下 `FZF_*`、`RIPGREP_CONFIG_PATH` 环境变量。
`extras.enable = 0` 时 `:CvInfo` 和 `cavim-doctor` 显示“已关闭”，与加载失败区分。测试会检查没有任何全局映射与
Cavim 的缓冲区映射互为前缀（否则 Vim 要等 `timeoutlen`）。

## 代码模板

一个引擎（vim-vsnip）覆盖三种来源，互不重复：

1. **服务端片段**：补全菜单里 `module`、`interface`、`package`、`class`、`function`、`task`、`always_ff`、
   `always_comb`、`always_latch`、`covergroup`、`generate`、`case`、`for`、`foreach`（按上下文给）。
   yegappan/lsp 自己只插入标签文字；我们在 `CompleteDone` 时把片段体交给 vsnip 展开。
2. **随包模板库** `snippets/verilog.json`、`snippets/systemverilog.json`：用短前缀，不和服务端的重名
   （测试强制）。`.v` 文件得到 Verilog-2001 写法，`.sv` 得到 SV 写法。

   | 前缀 | 内容 |
   |---|---|
   | `ffar` `ffsr` `ffen` | 异步复位 / 同步复位 / 带使能的寄存器，`<= #DLY`。带 `#DLY` 的片段展开时，模块里还没有 `DLY`（参数或 localparam；`` `define DLY`` 不算，`#DLY` 用不到宏）就先补一行 `parameter DLY = 0.1;`：模块层有 `// Local parameters` 小节时放在它下面，否则放在结束模块头的 `);` 之后（有 `timeunit`/`timeprecision` 时在它们后面） |
   | `comb` | 组合 always |
   | `fifo` `stream` | 8 位数据，分别声明 `wr_*/rd_*` 和含 `last` 的 `in_*/out_*`，握手信号与数据同组 |
   | `isp` | 8 位图像流，含 `valid/ready/data` 和帧、行首尾标志 |
   | `axi` | AXI4-Lite 的 `axi_mst_*`、`axi_slv_*` 两组内部信号，地址和数据默认 32 位，按 AW、W、B、AR、R 排列 |
   | `fsm` | `cur_st/nxt_st` 状态寄存器（`<= #DLY`）+ 次态逻辑（SV 用 enum + unique case） |
   | `cnt` `sync2` `edge` | 计数器、两级同步器、边沿检测，`<= #DLY` |
   | `genfor` `ifdef` `ram` | 带标签 generate for、`` `ifdef``、双口 RAM（`<= #DLY`） |
   | `tb` `clkgen` `fsdb` | 测试平台：`TB_<名>`、`U_DUT`、时钟周期参数、复位在下降沿释放、`` `ifdef FSDB_DUMP `` 波形；时钟；FSDB dump（文件名和范围取光标所在模块） |
   | `sec1` `sec2` `rev` | 一级、二级分区横幅（80 列；`sec2` 离开插入模式时按标题长度补齐横线，`extras.banner_width`）；修改记录一行（下一版本号 +0.1、今天、作者） |
   | `asrt` `cov` `tdenum` `tdstruct` `modport` | （SV）断言、cover、typedef、带 modport 的 interface |
   | `uvmobj` `uvmcomp` `uvmseq` `uvmdrv` `uvmmon` `uvmtest` | （SV）UVM 组件；`uvmdrv`/`uvmmon` 从 `uvm_config_db` 取虚接口，取不到报 `uvm_fatal NOVIF` |

   上述接口片段只声明内部信号。每组的前缀是联动字段，可按 `Tab` 切换。
   补全菜单在前缀旁显示说明（`[v] Flop, async active-low reset …`），与服务端片段区分。
   正文用 `\t` 缩进，vsnip 按缓冲区的 `expandtab`/`shiftwidth` 展开；写法与格式化器输出一致，
   展开后 `:cvformat` 不改动（`test_snippets`）。
   个人模板放 `~/.vsnip/verilog.json` / `systemverilog.json`（VSCode 片段格式），优先于随包的。
   每条随包模板都由测试展开后交给服务端检查，无语法错误；也用 VCS 编译运行过。
3. **新建文件模板** `templates/`：新建空的 `.sv/.v` 时填 RTL 模板，`.svh/.vh` 填头文件模板；
   `:cvnew {rtl|top|tb|pkg|if}` 选其他种类（见 `docs/MANUAL.md`）。`extras.new_file_template`
   设为 0 关闭，设为目录路径则用该目录下的同名模板；作者默认 `$USER`，`extras.author` 可改。

## 语法与缩进

保留 Vim 9.2 内置的 Verilog/SV 语法和缩进，不用 vhda/verilog_systemverilog.vim。在 237 个文件
（OpenTitan、common_cells、e203、UVM）上的对比结果：

- vhda 缩进更准（与 lazyverilog-fmt 不一致的行：8% 对 83%）。但它在真实的 package / define 文件上，
  单行重缩进要 0.1–7 秒，有的文件 `gg=G` 超过 300 秒。它的 ftdetect 还会把 `.v` 改成
  `verilog_systemverilog` 文件类型，LSP 就挂不上了。
- 整文件缩进交给 `:CvFormat`（lazyverilog-fmt）。内置缩进只负责打字时的缩进，每行不到 1 ms。
- 修过 `` `ifdef`` / 端口表 / 例化之后（下表），在 80 个文件（OpenTitan、common_cells、e203，一半含
  `` `ifdef``）上 `gg=G` 与 lazyverilog-fmt 缩进不一致的行：含 `` `ifdef`` 的 93% → 61%，不含的 91% → 62%；
  80 个文件里只有 1 个多错 1 行。

在内置文件上的修复（`tests/test_syntax.vim`、`tests/test_indent_ifdef.vim`、`tests/test_indent_brace.vim`）：

| 问题（Vim 原样） | 修复 |
|---|---|
| 只有 define 的 `.v` 被识别成 `v`，`(* attr *)` 开头的被识别成 `coq`，没有高亮也没有 LSP | `g:filetype_v = 'verilog'`（`plugin/cavim.vim`，用户已设则不动） |
| `.v` 文件里没有 SV 高亮；`` `uvm_info `` 等自定义宏、`10ns`、`1step` 不高亮；转义标识符里的 `$` 当成系统任务 | `after/syntax/verilog.vim` |
| `.v` 文件 matchit 只有 13 对（没有 class、fork/join_*、interface、package…） | `after/ftplugin/verilog.vim` |
| 内置 SV 缩进的多行注释计数是脚本全局变量，从不清零。处理过一个注释在行中间结束的文件后，之后所有缓冲区都缩进到第 0 列 | `indent/systemverilog.vim`（内置文件的补丁副本） |
| module 体默认不缩进 | `after/indent/*.vim` 打开 `b:*_indent_modules` |
| `` `ifdef``/`` `elsif``/`` `else`` 后面的行多缩一级，`` `endif`` 后不回来，端口表、例化连线、always 块里越缩越深 | 条件编译行一律放第 0 列（敲完即跳），计算缩进时跳过它们，与 lazyverilog-fmt 一致。原有的 `b:systemverilog_indent_ifdef_off` 不再需要 |
| 多行端口表缩进 4 格（`indent_modules` 和括号各加一级）；`);`、`) (` 不回到开括号那一行 | 端口表一级；以 `)` 开头的行对齐开括号所在行；跨行 `( … );` 之后回到该语句的层级，模块头之后进 module 体 |
| 跨行 `{ … }`（`typedef enum/struct`、constraint、拼接）收尾的 `}` 和之后的行都多缩一级，每多一个 typedef 再多一级；跨行调用之后的 `end` 少缩一级 | `}` 对齐开花括号所在行，之后的行回到该层（`tests/test_indent_brace.vim`） |
| 用户设 `ignorecase` 时，名字与关键字只差大小写也当关键字 | 一律区分大小写 |
| `.v` 用另一套缩进 `GetVerilogIndent()`，以上问题都有 | `.v` 也用修过的 SV 缩进（`after/indent/verilog.vim`），`filetype` 仍是 verilog |

## 发现并修掉的问题

| 插件 | 问题 | 处理 |
|---|---|---|
| vim-signify | 每次打开文件 `v:errmsg` 留下 `E475`（对空字符串 `job_stop('')`） | 补丁 `vim-signify/0001` |
| vim-signify | sign 优先级 10 高于 LSP 错误（9），同一行改动标记盖住错误标记 | `g:signify_priority = 5` |
| vim-signify | 大改动文件（3 万行改动）Vim 卡 70 秒，且在 CursorHold 等事件上反复触发 | 超过 `extras.signify_max_bytes`（2 MB）的文件跳过 |
| vim-signify | 每个缓冲区为每种已安装 VCS 起一个探测进程（含 cvs、rcs…） | 只探测 git/svn/hg/perforce |
| vim-signify | 每打开一个文件就把 git、svn、hg、p4 各跑一次（`p4 info` 要连服务器）；光标每停 0.3 秒再跑一次 diff，没改动也跑 | 补丁 `vim-signify/0002`：只跑文件上层有 `.git` / `.svn` / `.hg` 的，p4 要有 `P4PORT` 等环境变量或 `~/.p4enviro`；停下时只在文本改过后才跑 |
| vim-signify | 两种工具都试过的文件，后结束的那个不减计数，打开约 50 个文件后新文件不再有标记 | 补丁 `vim-signify/0002` |
| vim-signify | 每打开一个文件，光标第一次停下时多跑一次 diff，没改动也跑（Vim 读完文件后 `b:changedtick` 还会加一） | 补丁 `vim-signify/0002`：文本没改过、只多一次计数的不算改动 |
| vim-vsnip | 第一次补全约 700 次文件访问（对不存在的文件也 `resolve()`），装在网络盘上时停约半秒 | 补丁 `vim-vsnip/0002`：先看文件在不在 |
| vim-mark | 默认映射带 `<unique>`，用户已映射 `<Leader>n` 或 `*` 时启动报 E227 | 关掉默认映射，由我们按需设置 |
| vim-mark | `<Leader>r`、`<Leader>gm` 让 `<Leader>rn/rt/rw` 和 `<Leader>g` 超时等待 | 改为 `<Leader>R`，`<Leader>gm` 不映射 |
| vim-mark | `<Plug>MarkSearchUsedGroupPrev` 报 E488（行尾多余 `:`） | 补丁 `vim-mark/0001` |
| vim-mark | `:MarkPalette` 给了不可用的名字后，下一次换配色所有标记颜色被清空 | 补丁 `vim-mark/0002`：保留原配色并报错 |
| ingo-library | `\v\d{2,3}` 被转换成 `\d\{2\,3\}`，`:Mark /\v…{m,n}/` 报 E554 | 补丁 `vim-ingo-library/0001` |
| fzf | 默认文件遍历把 `.svn/` 里的副本都列出来 | `$FZF_DEFAULT_COMMAND = 'rg --files'` |
| fzf | 预览/重载命令经 `$SHELL -c` 执行，tcsh 下每次读 `.cshrc`、`{ …; }` 语法不通 | `--with-shell="bash -c"` |
| fzf / rg | 搜索结果混入 `csrc/`、`*.daidir/`、`verdiLog/`、波形文件 | 随包 `etc/ripgreprc`（`$RIPGREP_CONFIG_PATH` 未设时用） |
| yegappan/lsp | 服务端的片段补全只插入标签，片段体丢失 | `CompleteDone` 交给 vsnip 展开 |
| yegappan/lsp | 诊断到达或刷新时会在回调里加载未加载的缓冲区，触发其 `BufRead` 自动命令（defaults.vim 的 `` normal! g`" ``），正在选择模式输入的片段字段首键被改成 `"`（在 gvim 里填新建文件的模板时） | 补丁 `lsp/0001`：未加载的缓冲区不加载，列号和行数按磁盘文件计算，显示时再放标记 |
| yegappan/lsp | 行尾诊断（`diagVirtualTextAlign: 'after'`）一条诊断一段文字，一行多条时折成多行 | 补丁 `lsp/0002`：每行只显示最严重的一条，后附 `(+N)` |
| yegappan/lsp | `User LspDiagsUpdated` 不说是哪个缓冲区，客户端没法等“这次修改的解析结果”，刚改完就要代码动作会拿到旧解析 | 补丁 `lsp/0003`：每个缓冲区记 `b:LspDiagsSeq`，插件据此等待 |
| yegappan/lsp | 诊断每次到达，八种文字属性各把整个缓冲区扫一遍；6 万行的文件里一次 80 多毫秒 | 补丁 `lsp/0034`：一次清掉八种（`test_diag_large`） |
| yegappan/lsp | 撤销、重做和 `:g/x/normal` 对每个改动行通知一次，几万行就是几万次；离开插入模式时每次都复制并过滤服务端列表 | 补丁 `lsp/0035`：两条消息之间超过 2000 次就先不听，下一条消息发全文，再接着听（`test_many_changes`） |
| yegappan/lsp | 大纲打开一次要请求并生成两遍；每个位置都换算编码；排序对每一对符号调用函数 | 补丁 `lsp/0036`：只请求一次，纯 ASCII 的文件不换算，按数字排序（`test_outline_large`） |
| yegappan/lsp | 回包紧跟在一条很长的诊断通知后面时，`ch_evalexpr()` 等到 2 秒超时：刚改完就 `gd`、`gr`、重命名，什么也找不到 | 补丁 `lsp/0037`：发请求后等回调（`test_reply_behind_diagnostics`） |
| vim-vsnip | 在占位符末尾输入的字符与后面的固定文字相同（`${1:标题} ----` 里输入空格）时，差异计算把插入算到占位符外，片段结束，下一个 `<Tab>` 变成输入制表符（在 gvim 里填新建文件的模板时） | 补丁 `vim-vsnip/0001`：跟随失败时把纯插入向左挪到等价位置再试 |
| yegappan/lsp | 每个匹配的片段都让 vsnip 建一棵脚本对象树来取文字，一个 10～60 毫秒，输入时一次卡几百毫秒 | 补丁 `lsp/0006`：常见写法直接取文字，其余仍交给 vsnip（`test_extras_snippet`） |
| yegappan/lsp | 把服务端对象传给 `def` 函数时，Vim 每次都要遍历它的全部值（78 个函数、初始化请求、上一条消息），一次 0.07～0.3 毫秒，每次按键几十次 | 补丁 `lsp/0007`：函数放进 `lspserver.fn`（`dict<func>`，不再逐个检查），消息改为参数传递。调用写作 `lspserver.fn.名字()` |
| yegappan/lsp | 每次改动都把整个文件复制一份再 `diff()`；撤销时 Vim 对每个恢复的行单独通知一次。6,000 行里撤销 `:%s` 要 18 秒，OpenC910 的 9,600 行文件里格式化后按 `u` 要 85 秒 | 补丁 `lsp/0008`：直接用 Vim 报告的改动行，合并后最迟 10 毫秒内或在下一条消息之前发出；对不上时发全文（`test_lsp`、`test_undo_large`） |
| yegappan/lsp | 每次修改后处理 200 条诊断要 250 毫秒 | 补丁 `lsp/0009`：位置一起换算，已有序就不再排序，去重只查一遍；`b:LspDiagsVersion` 记诊断对应的文本版本 |
| yegappan/lsp | 后台附加的缓冲区在 300 毫秒内被关掉时，行内提示的定时器仍去刷新它，报 `E158: Invalid buffer name` | 补丁 `lsp/0010`：缓冲区已不在就不刷新（`test_inlay_refresh`） |
| yegappan/lsp | 每条消息的 URI 都按缓冲区当时的名字生成。经符号链接打开的文件，位置列表或 `:cd` 会让 Vim 改名，此后诊断、格式化失效，重命名按旧文本写坏文件；`:saveas`、`:file`、首次 `:w 名字` 后新文件没有打开；`/项目/…` 这类路径的 URI 解不出文件名 | 补丁 `lsp/0012`：沿用打开时的 URI，用户改名时关旧开新（`test_document_uri`、`test_special_paths`） |
| yegappan/lsp | vsnip 片段在补全菜单里只有前缀，看不出是什么 | 补丁 `lsp/0005`：片段说明作为 `detail`，显示在菜单里 |
| yegappan/lsp | inlay hints 的回复不管文本是否已经又改过，照样显示（位置过时）；回复为空时旧提示留着 | 补丁 `lsp/0004`：只显示与当前 `changedtick` 对应的回复，空回复清掉旧提示 |
| yegappan/lsp | 大纲里每一类符号比上一类多缩进两格，后面的被截断或折叠；类名是 Variable、Object 这类通用名 | 补丁 `lsp/0038`：每类同一层，选项 `outlineKinds` 给出名字和顺序（`test_nav`） |
| yegappan/lsp | 服务端拒绝请求时，原因包在 `request textDocument/rename failed (…, error = RequestFailed)` 里 | 补丁 `lsp/0039`：只显示原因（`test_rename_wait`） |
| yegappan/lsp | 在没有名字开头的位置（如 `a = ` 后面）按 `Ctrl-Space` 没有任何提示，随后的 `Ctrl-E` 删掉已输入的文字 | 补丁 `lsp/0040`：返回空列表，Vim 显示 `Pattern not found`（`test_complete_nothing`） |
| yegappan/lsp | 重命名改到没打开的文件时，大纲换成那个文件 | 补丁 `lsp/0041`：不理会 Vim 内部临时窗口里的 `BufEnter`（`test_outline_window`） |
| yegappan/lsp | 打字时收到行内提示的回复会清掉旧提示又不画新的，文字左右移动 | 补丁 `lsp/0042`：保留旧提示，回到普通模式再刷新（`test_inlay_typing`） |

已知未改：

- vim-mark 的标记默认不跨会话保存。需要的话在 `~/.vimrc` 里 `set viminfo+=!`，注意与系统 Vim 7.4 共用 `~/.viminfo` 时它会丢掉这些行。
- 打开文件后第一次补全，服务端偶尔返回空列表（约十次里一次），弹窗不出现；再输入一个字符就会重新请求。
  pty 测试模拟了这一点，并记录发生的次数。
- signify 在 p4 服务器不可达时，那个缓冲区的标记会一直等到 p4 超时（不卡 Vim）。

## 选项（`g:cavim.extras`）

| 键 | 默认 | 说明 |
|---|---|---|
| `enable` | `1` | 0：一个都不加载 |
| `disable` | `[]` | 不加载的名字，如 `['vim-signify', 'fzf.vim', 'comment']` |
| `mappings` | `1` | 0：插件照常加载，但不设上表任何按键，也去掉插件自带的默认键 |
| `signify_max_bytes` | `2000000` | 超过此大小的文件不显示改动标记；文件变小后重新打开即恢复，用户自己写进 `g:signify_skip_filename` 的不受影响 |
| `new_file_template` | `1` | 0 关闭；字符串为模板目录 |
| `author` | `''` | 新文件头里的作者，空则用 `$USER` |

用户自己装了同名插件（例如用 vim-plug 装的 vim-mark）时，随包的那份不加载，状态显示为 `user`。
`:CvInfo` 和 `cavim-doctor` 会列出每个插件的状态。

## 升级一个插件

1. 改 `scripts/extras/pins.sh` 里的 commit。新版本至少发布两周。
2. 把 `build/extras` 移到回收站，运行 `scripts/fetch-extras.sh`，确认补丁还能打上。
3. `./scripts/run-tests.sh extras`，再按源码仓库的 `docs/BUILD.md` 重新打包，在 CentOS 7 上检查。
