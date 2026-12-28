scriptencoding utf-8
" Cavim -- the list of commands: what :cv shows, what <Tab> completes, and the
" names they had before 2026-12-24.
"
" Names are Cv + object + variant (CvConnect, CvConnectGroup); the commands that
" run an EDA tool have the tool's name (Vcs, Verdi).  plugin/cavim.vim defines
" the commands; tests/test_commands.vim checks that both agree.

if exists('g:autoloaded_cavim_commands')
  finish
endif
let g:autoloaded_cavim_commands = 1

" [group, [[name, arguments, what it does], ...]].  Arguments that do not start
" with [ are needed: :cv puts the command on the command line for them.
" What a new project needs comes first.
let s:groups = [
      \ ['工程', [
      \   ['CvProjectNew', '[DIR]', '生成 lazyverilog.toml'],
      \   ['CvProject', '[PROFILE [PROFILE]]', '查看工程配置，或比较两套配置'],
      \   ['CvProjectSwitch', '[PROFILE]', '切换仿真、综合等配置'],
      \   ['CvProjectAdd', '[FILE]', '把当前文件加进文件表'],
      \   ['CvProjectRescan', '', '重新读取工程文件'],
      \   ['CvInfo', '', '服务端和工程状态']]],
      \ ['编辑', [
      \   ['CvInst', 'MODULE [INST]', '例化模块，填好全部端口'],
      \   ['CvAutoWire', '', '补全缺失的信号声明'],
      \   ['CvAction', '', '光标处可用的代码动作：AutoInst、AutoArg、AutoFF 等'],
      \   ['CvFormat', '', '格式化整个文件或选区'],
      \   ['CvRename', '[NAME]', '重命名光标处的信号、参数、模块或实例，整个工程一起改'],
      \   ['CvNew', 'rtl|top|tb|pkg|if [FILE]', '按模板新建文件'],
      \   ['CvSeq', 'FIRST LAST [STEP]', '把当前行或选区按序号复制'],
      \   ['CvUndo', '', '撤销最近一次连线、批量更新或重命名，涉及的文件一起恢复']]],
      \ ['连线', [
      \   ['CvConnect', '[FROM] [TO]', '连接两个模块的端口，可以跨层次'],
      \   ['CvConnectGroup', 'A.out B.in [NAME]', '按前缀连接一组端口'],
      \   ['CvConnectExport', 'INST.out NAME', '把下级实例的一组端口或一个端口导出到当前模块'],
      \   ['CvConnectCheck', 'A.out B.in', '核对两组端口的方向、类型和位宽，不改文件'],
      \   ['CvInterface', '[INST1] [INST2]', '实例的端口和连线表，不写实例名时用光标所在的实例']]],
      \ ['层次', [
      \   ['CvTree', '', '模块层次树（按源码）'],
      \   ['CvTreeElab', '', '参数展开后的层次树'],
      \   ['CvTreeReverse', '', '反向层次树：谁例化了当前模块'],
      \   ['CvPath', '', '复制当前模块的实例路径'],
      \   ['CvOutline', '', '当前文件的大纲']]],
      \ ['追踪', [
      \   ['CvDriver', '[SIGNAL]', '信号的直接驱动'],
      \   ['CvLoad', '[SIGNAL]', '信号的直接负载'],
      \   ['CvTrace', '[SIGNAL]', '同时列出直接驱动和负载'],
      \   ['CvCone', '[SIGNAL]', '沿组合逻辑向两边追踪，到寄存器为止'],
      \   ['CvConeReg', '[SIGNAL]', '只列出组合逻辑两端的寄存器'],
      \   ['CvWidth', '[PATH]', '光标处实例的参数、端口类型和位宽'],
      \   ['CvMacro', '', '光标处宏的展开结果和条件分支'],
      \   ['CvMacroDef', '', '跳到宏实际使用的定义']]],
      \ ['改端口', [
      \   ['CvImpact', '[MODULE]', '端口改动影响到哪些例化'],
      \   ['CvUpdate', '[MODULE]', '选择并批量更新这些例化']]],
      \ ['检查', [
      \   ['CvLint', '', '检查当前文件'],
      \   ['CvLintAll', '', '检查整个工程'],
      \   ['CvLintChanged', '[files|lines]', '只看 Git 改动的文件或行'],
      \   ['CvLintBaseline', '', '把当前结果存为基线'],
      \   ['CvLintNew', '[new|existing|resolved|all]', '与基线比较，默认只列新增'],
      \   ['CvLintReport', '', '恢复最近一次增量检查的完整报告']]],
      \ ['EDA', [
      \   ['Vcs', '[ARGS]', '后台运行 VCS 编译和 lint'],
      \   ['VcsLog', '[FILE]', '读取已有的 VCS 日志'],
      \   ['SpyGlass', '[GOAL]', '后台运行 SpyGlass'],
      \   ['SpyGlassLog', '[FILE|DIR]', '读取已有的 SpyGlass 报告'],
      \   ['Verdi', '[ARGS]', '启动 Verdi 或跳到光标所在行'],
      \   ['VerdiTcl', 'CMD', '给运行中的 Verdi 发 Tcl 命令'],
      \   ['VerdiClose', '', '关闭 Verdi'],
      \   ['CvQf', '', '切换 Lint、VCS、SpyGlass 的结果列表'],
      \   ['CvEdaDetail', '', '当前结果的完整原文'],
      \   ['CvStop', 'VCS|SpyGlass|Verdi', '停止后台工具']]],
      \ ['波形', [
      \   ['CvWave', '[SIGNAL]', '把信号加入 Verdi 波形'],
      \   ['CvWaveGroup', 'PREFIX', '把同一前缀的信号加入波形'],
      \   ['CvWaveFsm', '[STATE]', '把状态机的相关信号加入波形']]],
      \ ['收藏', [
      \   ['CvFav', '', '收藏或取消收藏光标处的信号'],
      \   ['CvFavList', '[FILTER]', '收藏列表']]],
      \ ]

" Before 2026-12-24.  They still run; <Tab> gives the new name.
let s:old = {
      \ 'Format': 'CvFormat', 'Inst': 'CvInst', 'Interface': 'CvInterface',
      \ 'Connect': 'CvConnect', 'ConnectGroup': 'CvConnectGroup', 'ExportGroup': 'CvConnectExport',
      \ 'CvCheckGroup': 'CvConnectCheck', 'ConnectUndo': 'CvUndo',
      \ 'RtlTree': 'CvTree', 'RtlTreeElab': 'CvTreeElab', 'RtlTreeReverse': 'CvTreeReverse',
      \ 'Lint': 'CvLint', 'LintAll': 'CvLintAll', 'LintChanged': 'CvLintChanged',
      \ 'LintBaseline': 'CvLintBaseline', 'LintNew': 'CvLintNew', 'LintReport': 'CvLintReport',
      \ 'CvReg': 'CvConeReg', 'CvFavs': 'CvFavList', 'SpyGlassReport': 'SpyGlassLog',
      \ 'CvProfile': 'CvProjectSwitch', 'CvToml': 'CvProjectNew', 'CvRescan': 'CvProjectRescan',
      \ }

" Commands that take the selected lines.
let s:ranged = ['CvFormat', 'CvAction', 'CvWave', 'CvSeq']

function! cavim#commands#names() abort
  let l:out = []
  for l:group in s:groups
    call extend(l:out, map(copy(l:group[1]), 'v:val[0]'))
  endfor
  return l:out
endfunction

function! cavim#commands#old() abort
  return copy(s:old)
endfunction

" Can the menu show Chinese?  (Not with LANG=C.)
function! s:chinese() abort
  return strchars(s:groups[0][0]) == 2 && strdisplaywidth(s:groups[0][0]) == 4
endfunction

" [[real name, arguments, label], ...]
function! s:entries() abort
  let l:out = []
  let l:chinese = s:chinese()
  for [l:group, l:commands] in s:groups
    for [l:name, l:args, l:what] in l:commands
      let l:typed = cavim#ui#pad_right(tolower(l:name) . (l:args ==# '' ? '' : ' ' . l:args), 38)
      call add(l:out, [l:name, l:args, !l:chinese ? l:typed
            \ : cavim#ui#pad_right(l:group, 8) . l:typed . l:what])
    endfor
  endfor
  return l:out
endfunction

" :cv -- pick a command and run it.
function! cavim#commands#menu(range, line1, line2) abort
  let l:entries = s:entries()
  " (The list of what there is: completion has no command, and no menu opens by itself.)
  let l:i = cavim#ui#select(map(copy(l:entries), 'v:val[2]'),
        \ 'Cavim    ' . (s:chinese() ? '补全：插入模式按 Ctrl-Space' : 'completion: Ctrl-Space in insert mode'))
  if l:i < 0
    return
  endif
  let [l:name, l:args; _] = l:entries[l:i]
  let l:range = a:range && index(s:ranged, l:name) >= 0 ? a:line1 . ',' . a:line2 : ''
  if l:args !=# '' && l:args[0] !=# '['
    let l:typed = empty(get(cavim#config(), 'lowercase_commands', 1)) ? l:name : tolower(l:name)
    call feedkeys(':' . l:range . l:typed . ' ', 'nti')
  else
    execute l:range . l:name
  endif
endfunction
