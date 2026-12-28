execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('protocol')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 750m
let s:before = getline(1,'$')
function! s:report(args) abort
  execute 'CvCheckGroup' a:args
  call TEqual(bufname('%'), 'CavimCheckGroup', 'report ' . a:args)
  let l:text = join(getline(1,'$'), "\n")
  if bufname('%') ==# 'CavimCheckGroup'
    call TTrue(&readonly && !&modifiable, 'read-only report')
    normal q
  endif
  return l:text
endfunction
call TEqual(cavim#cmdline#translate('cvcheckgroup U_A.out U_B.in'), 'CvCheckGroup U_A.out U_B.in', 'alias')
setlocal readonly
let s:axi = s:report('axi U_A.axi_mst0 U_B.axi_slv')
setlocal noreadonly
call TMatch(s:axi, 'AXI mst/slv', 'indexed role')
call TMatch(s:axi, 'missing .*awready.*wdata.*bvalid.*araddr.*rvalid', 'missing even on both ends')
call TMatch(s:axi, 'awvalid width conflict: 2 expected 1', 'both wrong width')
call TMatch(s:axi, 'wvalid direction conflict: expected output', 'both W reversed')
call TMatch(s:axi, 'bresp direction conflict: expected input', 'B reversed')
call TMatch(s:axi, 'arready direction conflict: expected output', 'AR ready reversed')
call TMatch(s:axi, 'rdata .*width conflict: 32/16', 'R data mismatch')
call TMatch(s:axi, 'awaddr .*type conflict', 'signed mismatch')
call TMatch(s:axi, 'wlast .*type conflict', 'two-state to four-state wire blocked')
let s:apb = s:report('U_A.apb_mst U_SAME.apb_slv')
call TMatch(s:apb, 'APB mst/slv .*net:pixel / net:pixel', 'APB same clock')
call TFalse(s:apb =~# 'missing\|conflict\|CDC plan', 'valid APB')
call TMatch(s:apb, 'prdata  input .* / output', 'return path')
call TMatch(s:report('U_A.axis_mst U_B.axis_slv'), 'tkeep width conflict with tdata', 'AXIS lanes')
call TMatch(s:report('stream U_A.bad U_B.bad'), 'bad.data implicit .*actual .* (4)', 'actual before widening')
call TMatch(s:report('U_A.out U_UNKNOWN.in'), 'net:pixel / unknown', 'complex clock unknown')
call TMatch(s:report('TOP.U_L.U_SRC.out U_R.U_DST.in'), 'net:pixel / net:core .*CDC plan required', 'trace through equal local names')
call cavim#config_set({'test_confirms': [1], 'test_inputs': []})
messages clear
ConnectGroup U_A.dup U_B.in link
call TMatch(execute('messages'), 'duplicate field', 'duplicate suffix')
ConnectGroup U_A.out U_SAME.out link
call TMatch(join(g:cavim_last_confirm_preview), 'role conflict', 'same role')
call TEqual(getline(1,'$'), s:before, 'same role rejected')
" (1, 0: refused in the preview, then cancelled.)
call cavim#config_set({'test_confirms': [1,0,1,1,2], 'test_inputs': ['  ', 'async FIFO']})
ConnectGroup U_A.axi_mst0 U_B.axi_slv link
call TMatch(join(g:cavim_last_confirm_preview), 'wvalid direction conflict', 'automatic checks')
ConnectGroup U_A.out U_B.in link
call TEqual(getline(1,'$'), s:before, 'empty CDC plan cancels')
ConnectGroup U_A.out U_B.in link
call TMatch(g:cavim_last_confirm, 'CDC plan: async FIFO', 'dedicated confirmation')
call TEqual(getline(1,'$'), s:before, 'CDC cancel')
call cavim#config_set({'test_confirms': [1,1,1], 'test_inputs': ['external FIFO']})
ConnectGroup U_A.out U_B.in link
call TMatch(join(getline(1,'$')), 'wire \[7:0\] link_data;', 'confirmed')
ConnectUndo
call TEqual(getline(1,'$'), s:before, 'undo')
call cavim#config_set({'clock_domains': {'TOP.U_A.out': 'pix', 'TOP.U_SAME.in': 'bus'}, 'test_confirms': [1], 'test_inputs': []})
ConnectGroup U_A.out U_SAME.in link
call TMatch(join(g:cavim_last_confirm_preview), 'domain:pix / domain:bus .*CDC plan required', 'explicit domains override nets')
call TEqual(getline(1,'$'), s:before, 'overridden crossing blocked')
let s:blocks = readfile(s:dir . '/blocks.sv')
call cavim#config_set({'test_confirms': [1,1,1], 'test_inputs': ['FIFO in wrapper']})
ConnectGroup U_L.U_SRC.out U_R.U_DST.in pipe7
call TMatch(g:cavim_last_confirm, 'CDC plan: FIFO in wrapper', 'cross hierarchy gate')
call TMatch(join(getline(1,'$')), 'wire \[7:0\] pipe7_data;', 'cross hierarchy apply')
ConnectUndo
call TEqual(getline(1,'$'), s:before, 'cross hierarchy undo')
call TEqual(readfile(s:dir . '/blocks.sv'), s:blocks, 'wrapper restored')
call cavim#config_set({'test_confirms': [1]})
ExportGroup U_A.axis_mst pin
call TMatch(join(g:cavim_last_confirm_preview), 'tkeep width conflict', 'export protected')
call TEqual(getline(1,'$'), s:before, 'invalid export rejected')
call TEqual(readfile(s:dir . '/top.sv'), s:before, 'disk unchanged')
unlet g:cavim.test_confirms
call cavim#config_set({'auto_confirm': 1, 'test_inputs': ['external FIFO']})
call feedkeys("\<CR>", 't')
ConnectGroup U_A.out U_B.in link
call TEqual(getline(1,'$'), s:before, 'auto_confirm cannot bypass CDC, Enter cancels')
call TDone('test_protocol')
