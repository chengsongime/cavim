Cavim Vim 离线包（CentOS / RHEL 7 及更新版本，x86_64）
=============================================================

内含：Vim 9 / gvim（GTK2）、yegappan/lsp 客户端、cavim 插件、
lazyverilog-lsp / -fmt / -lint / -rtltree（上游 v2.3.2 加上本项目的改动）
及其所需的 glibc 2.28，
以及附带插件：easy-align、vim-mark、signify、surround、vsnip 代码模板、fzf + rg。
不需要 root、不需要联网、不改动系统里原有的 vim/gvim。

安装
----
    tar xzf cavim-el7-*.tar.gz
    cd cavim-el7-*/
    ./install.sh                 # 装到 ~/.local/cavim，命令链接放 ~/bin

    ./install.sh --prefix /proj/tools/cavim --bindir /proj/tools/bin
                                 # 装到组内共享目录，见下面“几个人共用一份”

install.sh 会把命令目录写进 ~/.bashrc 和 ~/.cshrc（有 ~/.tcshrc 时也写），新开终端即可用；
当前终端先执行一次 source ~/.cshrc; rehash（bash：source ~/.bashrc）。只加一段带
“Cavim PATH”标记的内容，重装时替换，卸载时删除；不想改这些文件就加 --no-path。
也可以不安装，直接运行解压目录里的 bin/cavim。

文档
----
装好以后，文档都在这个目录里：

    ~/.local/cavim/current/vim/share/vim/vimfiles/pack/cavim/start/cavim/docs/

    QUICKSTART.md     从一个已有的 RTL 工程开始，第一次用先看它
    MANUAL.md         全部命令、按键和选项
    KNOWN_ISSUES.md   已知问题和绕法
    CHANGELOG.md      每一版改了什么
    EXTRAS.md         附带插件和代码模板
    RTL_STYLE.md      RTL 编码规范

用 --prefix 装在别处的，把 ~/.local/cavim 换成那个目录。下文写的“插件目录”
是 docs/ 的上一级。

使用规则
--------
1. 每次自动生成代码或跨文件修改（重命名、连线、批量更新）之后，看一遍改动
   （git diff），再用 VCS 编译。
2. :cvlint 没有报告不等于没有问题，它不代替 SpyGlass、CDC 和综合的检查。
3. 大改之前先提交到版本库。改错了用 :cvundo 恢复。

第一次用在自己的 RTL 工程上
--------------------------
    source EDA环境脚本; cd 工程根目录; cavim 顶层文件
    :cvprojectnew     生成 lazyverilog.toml，填上 vcode（filelist）和 top（顶层）
    :cvproject        没有 Check 一节，就说明文件都找到了
    :cvlintall        检查整个工程；:cvtreeelab 看层次；:vcs 跑 VCS
分步说明见 ~/.local/cavim/current/docs/QUICKSTART.md（安装前在解压目录的 docs/ 里）。
在 Vim 里 :cv 列出全部命令，:help cavim 有简短说明。

命令
----
    cavim                 打开 gvim（会读你自己的 ~/.vimrc），只有这一个入口
                          比较两个文件：cavim -d 旧 新    只读查看：cavim -R 文件
                          要有图形桌面；ssh 登录的加 -X
    cavim --alone 文件    同上，但不读 ~/.vimrc 和 ~/.vim（查是不是自己的插件引起的问题）
    cavim-doctor          自检：Vim、GUI、服务端、你的 ~/.vimrc 启动是否报错
    cavim-selftest        跑完整功能测试（约 2 分钟），不启动真实的 VCS/SpyGlass/Verdi
    cavim-selftest --eda  连同真实的 VCS/SpyGlass/Verdi 一起测（要许可证，时间看工具快慢）
    cavim-fmt             命令行格式化（脚本、Makefile 里用）
    cavim-lint            命令行 lint
    cavim-rtltree         命令行打印模块层次
                          （原名 lazyverilog-fmt / -lint / -rtltree 也能用）

在 Vim 里
--------
    :cv                         全部命令的菜单：输入文字过滤，回车执行
    :cvformat  :'<,'>cvformat   格式化整文件 / 选区（保存时自动格式化见 lazyverilog.toml）
    :cvlint  :cvlintall         诊断列表
    :cvtree  :cvtreereverse
    :cvinterface <inst> [<inst2>]   :cvconnect <m1> <m2>
    :cvautowire  :cvaction  :cvinfo
    :cvprojectadd               把当前文件加进 filelist
    :cvundo                     撤销最近一次连线、批量更新或重命名
    gd 跳定义  gr 引用  K 悬停  <leader>rn 重命名  <leader>ca 代码动作  <leader>f 格式化
    折叠按服务端的块结构：zM 全收起，zR 全展开，za 切换当前块
    性能自测：在项目根目录运行插件目录下的 scripts/perf/run-perf.sh 顶层.sv 大文件.sv

附带插件
--------
    ga{动作}{符号}        对齐：gaip= 赋值，gaip/ 注释，gaip( 例化端口连接
    \m  \R  \n           标记信号（多色高亮）/ 按正则标记 / 清除；* # 在标记间跳
    ]c  [c                下/上一处版本库改动（git/svn/hg/p4，行号栏有标记）
    ys{动作}e  V…Se       用 begin/end 包起来（E：带标签）；cs"' ds( 等改/删括号引号
    gcc  gc{动作}         注释/取消注释
    Ctrl-P                找文件      \g 全工程搜索（边输边搜）   \G 搜光标下单词
    \b                    切换缓冲区  :Cfilter /pat/ 过滤 quickfix 列表
代码模板：插入模式输入前缀后按 Ctrl-J 展开，Tab / Shift-Tab 在字段间跳：
    ffar ffsr ffen comb fsm cnt sync2 edge genfor ifdef ram tb clkgen fsdb
    （.sv 另有）asrt cov tdenum tdstruct modport uvmobj uvmcomp uvmseq uvmdrv uvmmon uvmtest
打字时自动弹出补全菜单：↓ 选中后回车，或 Ctrl-Space 选中第一项再回车
（不想自动弹出：let g:cavim = {'auto_complete': 0}，要用时按 Ctrl-Space），
其中的 module / always_ff / case / for 等也会展开成完整结构。
新建空的 .sv/.v/.svh/.vh 文件时自动填文件头和 module 骨架。
个人模板写在 ~/.vsnip/systemverilog.json（VSCode 片段格式）。
不想要某个插件：let g:cavim = {'extras': {'disable': ['vim-signify']}}
详见 ~/.local/cavim/current/docs/EXTRAS.md。

EDA 工具（VCS / SpyGlass / Verdi）
---------------------------------
先 source EDA 环境脚本，再启动 cavim（工具要在 PATH 里）。
设计文件列表直接用 lazyverilog.toml 的 [design] vcode，不用另配。

    :vcs                  后台跑 VCS 编译 + lint，跑完结果进 quickfix
    :vcslog 路径/vcs.log  读已有的 VCS 日志
    :spyglass             后台跑 SpyGlass lint/lint_rtl（:spyglass 别的goal）
    :spyglasslog 路径  读已有的 moresimple.rpt（也可给报告目录）
    :verdi                打开 Verdi 并定位到光标所在行；Verdi 已开则只定位
                          （普通模式 \vd 同效）
    :verdiclose           关闭 Verdi

quickfix 里 :cnext / :cprev 逐条跳转，:copen 重新打开列表。
Verdi 里点 "Edit Source"（外部编辑器）会把文件送回当前 gvim 并跳到该行。
工具输出放在 <项目根>/.cache/lazyverilog/eda/。顶层模块、额外参数等写在工程的
lazyverilog.toml 里，不用改 ~/.vimrc（全部选项见 ~/.local/cavim/current/docs/MANUAL.md）：

    [eda]
    top = "tb_top"                  # VCS、Verdi 的 -top；SpyGlass 先用 [design] 的 top
    spyglass_goal = "lint/lint_rtl"

项目根目录下的 *.sgdc 和 *.awl 由 :spyglass 自动读入，不用配置。

项目配置
--------
在项目根目录放 lazyverilog.toml，最小写法：

    [design]
    vcode = "sim/filelist.f"        # 现有的 .f 直接用

    [compilation]
    background_compilation = false  # true：编辑时就显示语义诊断（位宽不匹配、未知模块等）

注意：
- background_compilation 默认关闭：编辑、保存、撤销都不触发编译，编辑器里只显示
  语法和 lint 诊断。未声明的名字、位宽截断、端口不匹配、缺少的模块用 :cvlint
  （当前文件）或 :cvlintall（整个工程）检查，结果和这个选项打开时一样。
  把它改成 true 以后，每次停止输入约 1.5 秒就在后台编译一次，大工程会占用
  较多 CPU 和内存。
- .f 里可以写 ${PROJ_ROOT} 这样的环境变量，取值来自启动 gvim 的 shell，
  所以先 source 项目环境脚本，再启动 cavim。
- 没有 toml 时服务端会自动索引文件所在的 git/svn/hg 仓库（家目录本身除外），
  不在仓库里就索引启动 gvim 的目录。超过 5000 个源文件会先询问。
- 格式化选项见 lazyverilog.toml 的 [format] 段。

从 lazyverilog-gvim 升级
-----------------------
本项目原名 lazyverilog-gvim。直接运行 ./install.sh 即可。命令换了前缀：lvim、lgvim
改为 cavim，lv-doctor 等改为 cavim-doctor，Vim 里的 :lvinfo 等改为 :cvinfo。
旧的 g:lazyverilog_gvim、g:lazyverilog_gui 设置、收藏、lint 基线和撤销历史继续有效。
旧版可用 ~/.local/lazyverilog/current/uninstall.sh 删除。
详见 ~/.local/cavim/current/docs/MANUAL.md。

退回旧版本
----------
装新版本不会删除旧版本。运行旧版本自己的 install.sh 就切回去：

    ls ~/.local/cavim
    ~/.local/cavim/cavim-el7-旧版本号/install.sh

然后重新打开 gvim，用 cavim-doctor 核对版本。设置、收藏、lint 基线和撤销历史
都还在。安装时用过 --prefix、--bindir 的，要带上同样的参数。
旧目录已经删掉的，解压旧的离线包再运行 install.sh。
每个版本约 60 MB（20261229-ffb84db 及以前约 120 MB），不会自动删除，install.sh
结束时会列出来。确定不用了，可以自己删掉旧版本的目录，
不要删 current 指着的那个。

几个人共用一份
--------------
可以装一份给几个人用。装的人先执行 umask 022，再运行带 --prefix 和 --bindir 的
install.sh（见“安装”），目录要让别人能读。其他人不用运行 install.sh，自己做两件事：

1. 把命令目录加进 PATH。
   ~/.cshrc：  setenv PATH /proj/tools/bin:${PATH}
   ~/.bashrc： export PATH=/proj/tools/bin:$PATH
2. 装随包的字体（不装也能用，会换成系统里的字体）：
   mkdir -p ~/.fonts/cavim; cp /proj/tools/cavim/current/fonts/*.ttf ~/.fonts/cavim/
   fc-cache -f ~/.fonts

设置、收藏、撤销历史和缓存放在各人自己的家目录里，互不影响。装的人升级或退回
版本，所有人下次启动时一起变。
cavim-doctor 提示缺字体时照上面第 2 条做，不要按它说的再运行 install.sh。
这种用法只在别的 Linux 系统上用两个账号试过，没有在 CentOS 7 上试过，也没有
试过 gvim 窗口。

报告问题
--------
写到 https://github.com/chengsongime/cavim/issues
写清楚做了什么、看到什么、应该是什么，再附上：

    cavim-doctor     在终端运行，全部输出（有版本号）
    :cvinfo          在 Vim 里运行，窗口里的内容
    :messages        在 Vim 里运行，出过的提示
    底部最后一行提示

那个网页是公开的，谁都能看到。上面这些文字里有用户名、文件路径和模块名，发之前
看一遍，改掉不能公开的。不要贴公司的 RTL、vcs.log 等工具日志和 SpyGlass 报告，
它们带有设计内容。需要时另写一个能重现问题的小例子。
没有提示就改错了 RTL、Vim 退出、卡住超过 10 秒：停下来，保留现场，马上报告。

卸载
----
    ~/.local/cavim/current/uninstall.sh

它删除全部版本、命令链接、启动文件里的 PATH 设置和随包字体。下面这些留着，
重装后接着用；不要了再自己删除：

    ~/.vimrc                      你自己的设置
    ~/.local/share/cavim          信号收藏、lint 基线、Verdi 设置
    ~/.cache/cavim                撤销历史
    ~/.cache/lazyverilog          没有配置文件的工程的索引
    工程里的 .cache/lazyverilog   索引、VCS 和 SpyGlass 的运行结果

用 --prefix 装在别处的（见上），运行那里的 uninstall.sh，只删除那一份：

    /proj/tools/cavim/current/uninstall.sh

版本信息见 VERSION。
