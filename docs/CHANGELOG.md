# 更新记录

20261228 以前的离线包没有在这里发布，下面保留它们的更新内容。

每个版本一节，新的在上面。版本用“日期-提交号”，从稳定版 1.0.0 起改用版本号。装的是哪一版，看 `cavim-doctor` 的输出。现有的问题见[已知问题](KNOWN_ISSUES.md)。

“默认值变化”是升级后不改设置也会看到的不同。

## 20261229-8c01f70

这一版解决和你自己装的 Vim 插件冲突的问题。Cavim 照常读 `~/.vimrc` 和 `~/.vim`，插件不用卸载；下面的处理只对 Verilog / SystemVerilog 文件起作用。

### 新增

- `cavim --alone 文件`：不读 `~/.vimrc` 和 `~/.vim`，用来判断一个问题是不是自己的插件引起的。
- `:cvinfo` 和 `cavim-doctor` 列出找到了哪些会冲突的插件、怎么处理的。
- 选项 `quiet_others`：设成 `0`，Cavim 不动你的其他插件。

### 修复

- 装了 `verilog_systemverilog.vim` 一类插件，或 `~/.vimrc` 里把 `.v`、`.sv` 设成别的文件类型时，补全、检查和跳转都不启动。现在类型会改回来。
- `~/.vim` 里另有一份 `yegappan/lsp` 时，加载的是那一份，缺少 Cavim 需要的修改。现在总是用随包的。和 `vim-lsp` 也能同时装。
- 自己的插件映射了回车或 `<Tab>`（vim-endwise、Supertab、SnipMate 等）时，在 RTL 文件里不起作用，或挡住代码片段的跳转。现在两边都能用。
- 装了 UltiSnips、YouCompleteMe 时，每次启动都弹出"没有 Python"的提示。随包的 Vim 没有 Python，这两个插件用不了，现在不再提示。
- 自己的插件启动时报错，`cavim-doctor` 只说"没有输出"。现在列出具体的错误。

### 默认值变化

- 自动弹补全菜单的插件（coc.nvim、asyncomplete、AutoComplPop、MUcomplete、neocomplcache 等）和自动检查的插件（ALE、Syntastic）在 RTL 文件里关掉，只留 Cavim 的。其他文件里照旧。
- auto-pairs、delimitMate 在 RTL 文件里不再配对 `'` 和 `` ` ``。
- 装了 vim-gitgutter 时，用它显示改动标记，随包的 vim-signify 不启动。

## 20261229-74d3a5b

这一版主要是体积变小：安装后从约 120 MB 降到约 60 MB，下载从 44 MB 降到约 22 MB。编辑、检查、跳转等功能和速度不变。

### 新增

- `install.sh` 结束时列出可以删掉的东西：解压目录，以及 `~/.local/cavim` 下各个旧版本和它们的大小。它不会替你删除。

### 修复

- 服务端和 `lazyverilog-fmt`、`lazyverilog-lint`、`lazyverilog-rtltree` 合成一个程序，后三个是指向它的链接，命令和用法不变。
- 测试用的文件打成一个压缩包，`cavim-selftest` 运行时自己解开。

### 默认值变化

- 随包的 Vim 去掉了芯片项目里用不到的部分：旧版本的更新说明，其他操作系统的帮助，英文和中文以外的教程，冷门语言的语法文件。Verilog / SystemVerilog、VHDL、Tcl、SDC、SPICE、Python、Perl、各种 shell、Makefile、CMake、C/C++、JSON、YAML、TOML、XML、HTML、Markdown 等约两百种都在。要用去掉的语言，把它的语法文件放到 `~/.vim/syntax/`。

## 20261229-ffb84db

### 新增

无。

### 修复

- 工程还在索引时执行 `:cvupdate`，模块里 `` `ifdef `` 下的端口可能被当成已删除，实例上的连线被注释掉。现在先等索引完成（最多 5 秒），等不到就提示稍后再试，不改代码。
- `:cvupdate` 更新 interface 的实例时，`` `ifdef `` 下的端口不再被当成已删除。
- 服务器没有响应时，`:wall` 在慢盘（如 NFS 主目录）上不再每个文件各等 3 秒，所有文件一共最多等 3 秒。
- 机器很忙时，`K`、`:cvdriver` 等查询偶尔不显示"正在等待服务器"的提示，超时也不生效。原因在 Vim 本身，已在随包的 Vim 里修好，补丁见 `licenses/vim-patches`。
- 打开版本库里的文件后，光标第一次停下时不再多启动一次 `git diff`（没有改动时本来就不该启动）。

### 默认值变化

无。

## 20261229-9c8a1c7

### 新增

- 写 `` `include " `` 时，在引号后和每一级目录后自动列出文件。

### 修复

- `:cvlintall` 列出很多条（十几万条）之后，格式化或撤销一个大文件可能卡十几秒，现在不到一秒。改在随包的 Vim 里，补丁见 `licenses/vim-patches`。
- `cavim-selftest` 不再加载你自己 `~/.vim` 里的插件和包。以前其中一个启动时报错（例如 `automatic-verilog` 的 `rtl.vim`：`E174: Command already exists ... RtlTree`），所有测试都会失败，而安装本身没有问题。
- 登录 shell 是 csh 或 tcsh 时，`cavim-selftest` 不再有几十项失败。
- `cavim-selftest` 每项测试的时限从 120 秒放宽到 600 秒，机器或工具慢时不再误报失败；结尾给每个失败项写一行原因。
- 登录 shell 是 csh 或 tcsh 时，`:cvlintchanged` 能读 Git 改动了，以前报 `Git failed`。
- 你自己的插件里有和旧命令名（`:RtlTree`、`:Format`、`:Lint`、`:Connect` 等）同名的命令时，用你的那个：以前会被换成本插件的，或者因为重名而报 `E174`。本插件的功能用新名字，如 `:cvtree`。
- 端口很多的实例上按 `K` 或 `:cvwidth`，弹窗出来快约一倍（567 个端口：约 95 毫秒降到约 52 毫秒）。
- 停下来不动时，gvim 不再去读几百个菜单文件。家目录在网络盘上时，这里会卡一下。
- 左侧的版本改动标记启动的后台命令少了：光标移动而文件没改时不再启动，只调用文件所在仓库用的那个工具。
- 登录 shell 是 csh 或 tcsh 时，启动 gvim 不再为了选字体而多跑一遍 `~/.cshrc`。
- 一次打开约 50 个文件之后，左侧的版本改动标记不再消失。
- 工程没有 `lazyverilog.toml` 时，打开第一个文件的那条提示不再可能要你按回车（`Press ENTER`）。

### 默认值变化

- 打字时又会自动弹出补全菜单（`auto_complete` 默认为 1）。用 `↓` 选中，或按 `Ctrl-Space` 直接选中第一项，再按回车；没有选中时，回车照常换行。不想自动弹出：`let g:cavim = {'auto_complete': 0}`。
- `cavim-selftest` 默认不再启动真实的 VCS、SpyGlass、Verdi；要连它们一起测，用 `cavim-selftest --eda`。

## 20261228-55f4976

### 新增

- 无。

### 修复

- `:cvupdate` 不再把只是移到 `` `ifdef `` 之下的端口的连接、参数的值注释掉，也不再把 `` `ifdef `` 之下的新端口写成没有条件的，预览说明怎么做；`:cvinst` 和 AutoInst 写新例化时列出这些端口。
- `:cvconnectgroup`、`:cvconnectexport`：例化头在 `` `ifdef `` / `` `else `` 里时，新连接写在 `` `endif `` 后面，每种配置都有；另一个分支已经接了的端口、条件外的空连接 `.p ()`、全在 `translate_off` 里的连接表都不写，并说明原因。模块开头有 `timeunit` 时，线声明写在它后面。
- `:cvupdate` 到宏、`` `include `` 的文件和模块体里去查端口和参数的 `` `ifdef ``，关着的连接和参数值不再被注释掉；查不到时保留，并说明到哪里看。模块自己的文件里总是定义的宏不再要求加 `` `ifdef ``，对应的端口直接写上。
- `:cvconnectgroup`、`:cvconnectexport`：例化在 `` `ifdef `` 的每个分支里各有一份、要加端口的模块头各有一份、空的 `.p ()` 在别的分支里也有时，不再只改启用的那一份，说明原因，不写（没改好的写法见[已知问题](KNOWN_ISSUES.md)）；源端口在各分支里接不同的线时，不写，或写进同样的 `` `ifdef ``。同一个 `` `ifdef `` 里别的例化的连接不再造成误报。
- 端口、参数、模块名是转义名（`` \scan[0] ``）时，`:cvinst`、AutoInst、AutoWire、`:cvupdate`、`:cvconnect` 写的名字带反斜杠和后面的空格，不再有语法错误；`:cvnew tb` 给这些端口用普通的信号名；`:cvconnectgroup`、`:cvconnectexport` 不写这样的端口，并说明原因。
- 转义名后面的逗号和括号前面总有空格：以前 `:cvconnect` 可能写出 `` \o[0], `` 这样不合语法的代码。`:cvupdate` 可以在 `` `ifdef `` 旁边加转义端口；`:cvupdate`、`:cvimpact` 可以用 `m.od` 或 `\m.od` 这样的模块名；`:cvinterface` 显示转义名线的类型；`:cvnew tb` 不再给参数和端口起相同的名字。
- 一次修改里既给 `.x` 补上信号、又在它后面加新连接时，写出的代码不再是坏的。
- `:cvupdate`：带来端口或参数的宏紧跟在默认值后面（`` parameter int P = 1 `MORE ``）时，宏里 `` `ifdef `` 之下的连接不再被注释掉，说明条件。端口宏有一份默认的 `` `define ``、`` `ifdef `` 之下又有另一份时，默认那份的新端口不再写成没有条件的。
- `:cvconnectgroup`、`:cvconnectexport` 和跨层连接：同一个例化在各种宏配置里、或者对综合来说写法不一样时，拒绝并说明原因。以前可能重复连接、漏连，或者位宽只对当前配置正确，预览里没有提示。包括：例化名和 `(` 之间、连接的括号里有 `` `ifdef ``；各分支的模块不同；空的 `.p ()`、已有的连接或整个例化在 `translate_off` 和 `translate_on` 之间；位宽用到的 `localparam` 在后面的 `` `ifdef `` 里又声明一次。
- 例化在各 `` `ifdef `` 分支里给的参数不同时，`:cvconnectgroup`、`:cvconnectexport` 按端口判断，能证明位宽和类型与这些参数无关的才连接：1 位、固定范围、`包名::名字`、各分支写法相同的参数，以及由这些得到的子模块 `localparam` 和 `typedef`；其余拒绝并说明原因。`` `ifdef `` 里的 `defparam`，以及写法相同、但用到的 `localparam`、类型、`import` 或宏在父模块文件里按 `` `ifdef `` 有不同声明的参数，也算不同；新线的位宽写的就是这个名字时照常连接。
- `:cvconnectgroup`、`:cvconnectexport`：参数由函数、在 `` `ifdef `` 里声明的线网或端口的 `$bits`、层次路径、接口参数或类里的常数算出，而父模块文件里的 `` `ifdef `` 可能改变它时，也当作参数不同。子模块自己的参数或 `localparam` 在 `` `ifdef `` 的各分支里声明不同、端口位宽又用到它时，拒绝并写出它的名字。
- `:cvconnectgroup`、`:cvconnectexport`：写在没启用的两层 `` `ifdef `` 里的连接也算已有的连接，不会再接第二次。
- 模块里有很多同名例化（例如在多个 generate 块里）时，`:cvconnectgroup` 快很多：自造的例子里，60 个同名例化从一分钟以上降到两秒以内。声明、注释或 `begin`/`end` 上万行的文件比上一版慢，自造的例子里不超过 3 秒。
- `:cvupdate`：默认值后面的宏只是调用另一个宏、宏的内容是默认值加上更多参数、宏写在模块体里（`` `DECLS ``，内容是 `parameter D = 1;`）、参数在“包含文件再包含的文件”里，或者默认的 `` `define `` 和 `` `ifdef `` 之下的另一份分在不同的包含文件里时，不再把连接和参数值当成已删除而注释掉，预览说明条件。默认值后面的宏查不到内容时也保留，并说明到哪里看。
- 端口宏在多层 `` `ifdef `` 里反复定义时，`:cvupdate`、`:cvinst` 不再卡住（自造的例子从 20 秒降到 0.1 秒以内），提示也不再有几千个字符：条件太多时只写“a condition in `` `宏名 ``”。同一个条件在提示里只写一次。
- 换行是 CRLF 的大网表读得更快：20 万行时 `:cvinst` 从 2～3 秒降到 1 秒左右。
- 几千个端口的大模块里，`:cvinst`、`:cvupdate` 要多查 `` `ifdef `` 之下的端口，比上一版慢 10～30 毫秒，都在 0.2 秒以内。

### 默认值变化

- 无。

## 20261228-04624fb

### 新增

- 无。

### 修复

- `cavim-selftest` 在 `LANG` 不是 UTF-8 的环境（例如 `zh_CN.GB18030`）里不再全部失败；那是自检自己的问题，不影响 `cavim`。Vim 起不来时，自检只报一次原因，不再列出全部测试。
- `~/.vimrc` 里的 `set encoding=cp936` 使补全、跳转和检查不能用时，启动提示说出这个原因，不再说找不到 yegappan/lsp。
- 在几千行的模块里，`:cvinst` 快约两成，写出的内容不变。

### 默认值变化

- 无。

## 20261228-5d47793

### 新增

- 包内有[已知问题](KNOWN_ISSUES.md)和更新记录（本文）；[上手](QUICKSTART.md)和 `README.txt` 里有使用规则、报告问题和退回旧版本的方法。
- `lazyverilog.toml` 的 `[eda]` 可以写这个工程的 VCS、SpyGlass、Verdi 设置，不用改 `~/.vimrc`。
- 接手已有的工程：`:cvprojectnew` 先问用哪个文件表，再按工程现有的代码量出缩进、对齐和空格的写法，`:cvformat` 对原有代码的改动少很多。
- 新文件、代码片段、`:cvinst` 和打字时的缩进都按 `lazyverilog.toml` 写；`:cvinst` 按旁边的例化取名、留空行、用 `.clk_i,` 这样的简写。
- 补全会给出本模块的端口、参数、信号、函数，以及枚举值和 package 名。
- `Tab` 依次经过例化的参数、实例名和端口；`<C-]>`、`Ctrl` 加单击也能跳到定义；菜单里可以用鼠标和翻页键。
- `:vcs -top X`、`:verdi -top X`：换一个顶层，结果里写明用的是哪个。
- 第一次打开时有一行提示，`:help cavim` 可以查命令；安装完会显示手册的位置。

### 修复

- AutoInst 只补缺的端口和参数，其他行不动；例化前面的 `(* DONT_TOUCH = "TRUE" *)` 不再被删掉。
- AutoInst、AutoWire、`:cvconnect`、`:cvupdate` 等写代码的命令，不再把新内容写进 `translate_off` 区域或不该进的 `` `ifdef `` 分支；没有合适的位置时不写，并说明原因。还有几种 `` `ifdef `` 的情况没改好，见[已知问题](KNOWN_ISSUES.md)。
- `:cvupdate` 有一个例化不能更新时，其他的照常更新，并列出没更新的是哪个、为什么。
- 给结构体加字段后再 `:cvformat`，旁边的行尾注释仍然对齐；选中一段再格式化时，这一段的缩进和上下文一致。
- `:cvnew tb` 能认更多的时钟和复位名，分得清高有效和低有效（`rst_in` 是高有效，`rstb`、`resetb` 是低有效）；带类型参数的模块生成的测试平台能编译。
- `:cvlint` 的消息写明是哪个信号、另一处在哪里；只在一部分例化里成立的问题不再漏掉。
- `:cvprojectadd` 能加带空格的路径，不加磁盘上没有的文件。
- SpyGlass 一条规则都没查时会说明，不再像是通过了。
- `:vcs` 给出的仿真命令在任何目录都能用。
- `:cvinst` 在几千行的模块里不再要等一到三秒。
- 大工程改了代码以后，`:cvlintall` 从三秒左右降到不到半秒（OpenC910、NVDLA），内存少用约一半。
- 重命名：同名的 package 和 module 里有同名类型时，以前会一起改掉，现在拒绝并列出两处；工程里找不到的 package 可能遮住这个名字时，只列出，不改。
- 改动前的语法检查没有做成时会说明原因并询问，不再直接写入；保存最多等三秒。
- 跨文件修改碰到另一个 Vim 开着的文件，先列出来问；以前会停在半路，只写了一部分。
- 写文件中途失败（磁盘满、超出配额）时，磁盘上恢复成原来的内容。
- `:cvlint` 写明顶层以外哪些 `generate` 块没有查，不再说没有违规。
- 安全：Verdi 的控制端口只接受本次启动的 gvim；目录名、顶层名、宏定义里的特殊字符不会被当成命令执行；索引目录只有本人能看；自带的 Vim 升到 9.2.1611。
- 几个人共用一台机器时，每个人都能运行 `cavim-selftest`。

### 默认值变化

- 启动命令只有 `cavim`，它打开 gvim。`gcavim`、`cavimdiff`、`gcavimdiff`、`caview` 取消，安装时删掉以前装的这些链接（别人的同名链接不动）；自己写的别名和脚本要改。比较两个文件用 `cavim -d 旧 新`，只读查看用 `cavim -R 文件`；要等编辑器关闭的程序（如 `git commit`）用 `cavim -f`。
- 不再有终端版：没有图形桌面，或者桌面不让这个用户开窗口时，`cavim` 说明原因并退出。
- `install.sh --as-default` 取消，`vim`、`gvim` 还是系统自带的。
- `:cvnew x` 不写扩展名时，文件名是 `x.sv`。
- AutoInst 新写的例化，括号里的空格按 `[format.instance]`，和参数一样；以前设了 `keep_aligned_tables = true` 时端口不按它写。
- AutoFF 把都声明过的 `x_d` 和 `x_q` 当作一对，不用再设 `register_pattern`。

## 20261227-bd1dc88

### 新增

- 插入模式里，`Tab`、`Shift-Tab` 在例化的端口之间跳。
- `:cvconnectexport` 可以只导出一个端口，也接受 package 里的类型。
- `:cvundo` 也能撤销重命名，改过的文件一起恢复。
- `:cvnew 文件`：由文件名决定种类。
- 层次路径的补全可以穿过当前文件的 `generate` 块。

### 修复

- 顶层以外的测试平台里，多个驱动也会报。
- 文件表里有文件不存在时，`:cvconnectgroup` 等成组命令照常工作，并写出缺的是哪个文件。
- 工程还在建索引时，`:cvconnect` 说明正在建，不再说找不到模块。
- `:cvwidth` 在各实例的值都相同时不再问选哪个。
- `:cvaction` 生成的代码放在合适的位置；`:cvwidth` 和 `K` 的窗口里 `Ctrl-F`、`Ctrl-B` 滚动，`:cvinfo` 等窗口用 `q` 关闭。

### 默认值变化

无。

## 20261227-8070cad

### 新增

- 输入 `U_DUT.` 时补全下级实例里的名字。
- `Ctrl-Space` 打开补全菜单；`Tab` 展开代码模板，填入当前模块的时钟和复位名。
- 在层次树、报告和收藏里双击，打开那一行；`:cvwave` 可以用在端口名上；`K` 显示结构体时每个字段一行。
- 选项 `eda.spyglass_mthresh`。

### 修复

- `:cvconnect` 从光标所在的模块开始找。
- 文件有语法错误时也能用 `:cvinst`；`:cvautowire` 的位宽更准。
- `*.f` 按文件表打开；`:spyglass` 用 `[design].top`，测试平台不再一起检查。

### 默认值变化

- `:s` 和 `:g` 区分大小写。要忽略大小写，在模式里写 `\c`。

## 20261227-1fae844

### 新增

- `:cvrename`：改信号、参数、模块和例化名，整个工程一起改。
- `:cvprojectadd`：把当前文件加进文件表。
- `:cvnew tb` 按被测模块的端口生成测试平台。
- SpyGlass 的 CDC 目标：没有时钟约束时生成一份草稿。
- 连线预览里写出时钟域；状态栏显示当前配置；`:cvprojectswitch design` 回到默认配置。

### 修复

- 导出的端口接在最后一个端口后面，并且对齐。
- 命令名打错时，提示相近的命令。
- `:vcs` 的列表把错误排在前面，并写出启动仿真的命令。
- 各命令的提示写明原因。

### 默认值变化

- 在注释行里按回车，下一行不再自动加 `//`。要恢复：`let g:cavim = {'comment_continue': 1}`。

## 20261226-0084efa

### 新增

无。

### 修复

无。

### 默认值变化

- 补全菜单不再自动弹出，按 `Ctrl-X Ctrl-O` 打开。
- 行尾不再显示错误文字，只在行号栏做标记。
- 第 101 列的竖线不再显示。
- 列表窗口的高度随条数变化。

恢复原来的样子，写在 `~/.vimrc` 里：

```vim
let g:cavim = {'auto_complete': 1, 'diag_virtual_text': 1}
set colorcolumn=101
```

## 20261226-ca3200b

### 新增

- 选项 `backspace_key`；`:cvinfo` 里多一行 `backspace`，显示退格键的状态。

### 修复

- 终端设置了 `stty erase ^H`，或 `.vimrc` 里写了 `set backspace=1` 时，退格键删不了字。

### 默认值变化

- 上面两种情况下自动调整退格键。不要它改，设 `backspace_key` 为 `0`。

## 20261225-39174d2

### 新增

- [上手](QUICKSTART.md)：从一个已有的 RTL 工程开始。功能没有变化。

### 修复

无。

### 默认值变化

无。

## 20261225-46c1bc5

### 新增

无。

### 修复

- 没有 license 时，`:vcs` 说明原因，不再只列出日志的文件路径。
- 同一条 `:vcs` 命令跑两次，第二次也会重新编译并列出结果。
- 路径很长时，列表只显示最后几级目录，错误文字不会被挤出屏幕。

### 默认值变化

无。

## 20261224-1d1eb96

### 新增

- `[format] align_commented_code`：对齐被注释掉的代码，默认关闭。
- `install.sh` 把命令目录写进 shell 的启动文件；不要它写，加 `--no-path`。
- 补全菜单里，回车选中并展开，`Ctrl-E` 关闭。
- 没有语言服务时也能用 `:cvprojectswitch`。

### 修复

- 阻塞赋值和锁存器两条检查，对普通的 `always @` 也有效；锁存器的误报减少。
- 保存 `lazyverilog.toml` 后立即生效，没有文件表的工程也一样。
- `:cvproject` 把不影响使用的说明单独放一节。

### 默认值变化

- 新建的 `lazyverilog.toml` 里 `no_raw_always = false`，不再对普通的 `always` 报警告。已有的配置文件不受影响。

## 20261224-0e333fd

### 新增

- `:cvlint`、`:cvlintall` 检查一个信号有多个驱动。

### 修复

- 端口连接里 `'{字段: 值}` 的字段名不再报 `implicit net`。

### 默认值变化

无。

## 20261224-72a3519

### 新增

- 命令名统一成 `cv` 加对象加变体，`:cv` 列出全部命令。旧名字仍然可用，见[命令改名](MANUAL.md#命令改名2026-12-24)。
- `[lint].nowarn`：不想看的检查可以按编号关掉；列表里写出每条的编号。
- 没有 `lazyverilog.toml` 时提示一次；`:cvprojectrescan` 和 `:cvlint` 显示进度。

### 修复

- 重命名按作用域区分同名的东西，跨文件的 `类名::成员` 也一起改。
- 刚打开文件就重命名时，先等工程准备好。

### 默认值变化

无。

更早的版本没有列在这里。
