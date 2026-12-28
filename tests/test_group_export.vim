execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('group_route')
let s:top = s:dir . '/top.sv'
let s:left = s:dir . '/left.sv'
let s:right = s:dir . '/right.sv'
execute 'edit' fnameescape(s:left)
call TTrue(TWaitForServer(), 'server ready')
sleep 750m
function! s:text() abort
  return join(getline(1,'$'), "\n")
endfunction
function! s:yes() abort
  call cavim#config_set({'test_confirms': [1]})
endfunction
let s:original = getline(1,'$')
call TEqual(cavim#cmdline#translate('exportgroup U_SRC.out isp'), 'ExportGroup U_SRC.out isp', 'lowercase alias')
call s:yes()
ExportGroup U_SRC.out isp
call TMatch(s:text(), 'output wire \[11:0\] isp_data', 'export width')
call TMatch(s:text(), 'input wire isp_ready', 'reverse export')
call TMatch(s:text(), 'assign isp_data = local_data;', 'original output reused')
call TMatch(s:text(), '\.out_valid(isp_valid)', 'explicit open')
call TMatch(s:text(), '\.out_ready(isp_ready)', 'missing connection')
call TEqual(readfile(s:left), s:original, 'no save')
call s:yes()
ConnectUndo
call TEqual(getline(1,'$'), s:original, 'undo export')
call append(8, "    assign local_data = 12'd0;")
let s:bad = getline(1,'$')
call s:yes()
ExportGroup U_SRC.out isp
call TMatch(join(g:cavim_last_confirm_preview,"\n"), '2 drivers', 'multi-driver refused')
call TEqual(getline(1,'$'), s:bad, 'no partial edit')
call deletebufline(bufnr('%'),9)
call append(6, "        .out_ready(1'b1),")
let s:bad = getline(1,'$')
call s:yes()
ExportGroup U_SRC.out isp
call TMatch(join(g:cavim_last_confirm_preview,"\n"), 'existing input', 'input protected')
call TEqual(getline(1,'$'), s:bad, 'no silent rewire')
call deletebufline(bufnr('%'),7)
silent write
execute 'edit' fnameescape(s:top)
let s:before = getline(1,'$')
call cavim#config_set({'test_confirms': [2,1], 'test_selects': [2,3,4,0]})
ExportGroup TOP.U_ISP.U_SRC.out bus
call TMatch(s:text(), 'output wire \[11:0\] bus_data', 'nested output')
call TMatch(s:text(), 'input wire bus_ready', 'nested reverse')
call TFalse(s:text() =~# 'bus_valid', 'skipped member')
" top.sv is the active buffer: the edit is saved whole or not at all.
call TMatch(join(getbufline(bufnr(s:left), 1, '$'),"\n"), 'assign bus_data = local_data;', 'tap in hidden boundary')
call TEqual(readfile(s:left), s:original, 'hidden boundary not saved while top.sv is unsaved')
let s:left_post = getbufline(bufnr(s:left), 1, '$')
call TEqual(len(cavim#connect#last().files), 2, 'one undo record')
let s:post = getline(1,'$')
call setbufline(bufnr(s:left), 1, 'module LEFT( // later change')
call s:yes()
ConnectUndo
call TEqual(getline(1,'$'), s:post, 'conflicting later edit blocks whole undo')
call TMatch(execute('messages'), 'nothing undone', 'reason reported')
call setbufline(bufnr(s:left), 1, s:left_post[0])
call s:yes()
ConnectUndo
call TEqual(getline(1,'$'), s:before, 'nested undo top')
call TEqual(getbufline(bufnr(s:left), 1, '$'), s:original, 'nested undo leaf')
call TEqual(readfile(s:left), s:original, 'nested undo: leaf disk untouched')
call setbufvar(bufnr(s:left), '&readonly', 1)
call s:yes()
ConnectGroup U_ISP.U_SRC.out U_DMA.U_DST.in isp
call TEqual(g:cavim.test_confirms, [1], 'readonly stopped before confirmation')
call TEqual(getline(1,'$'), s:before, 'readonly no edit')
call TMatch(execute('messages'), 'read-only file', 'readonly diagnostic')
call TDone('test_group_export')
