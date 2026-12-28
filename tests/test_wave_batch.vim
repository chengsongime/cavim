execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('wave_batch')
execute 'edit' fnameescape(s:dir . '/leaf.sv')
call TTrue(TWaitForServer(), 'ready')
sleep 650m
call TEqual(cavim#cmdline#translate('cvwavegroup wr'), 'CvWaveGroup wr', 'alias')
call cavim#config_set({'eda': {'wave_scope': {'TOP':'/tb/dut'}}, 'test_selects': [-1,0]})
call search('wire fire')
call TEqual(cavim#wave#plan('wr',0,0), {}, 'cancel whole batch')
let s:p = cavim#wave#plan('wr',0,0)
call TEqual(sort(s:p.pairs), map(['wr_data','wr_hidden','wr_ready','wr_valid'], '["/tb/dut/U_A", v:val]'), 'direct members with exact prefix')
call TFalse(s:p.partial, 'complete elaboration')
call TEqual(cavim#wave#plan('TOP.U_B.wr',0,0).pairs[0][0], '/tb/dut/U_B', 'explicit sibling')
call TEqual(cavim#wave#plan('TOP.U_B.WR',0,0).pairs, [], 'case sensitive')
call cavim#instpath#remember(win_getid(), bufnr('%'), 'LEAF', 'TOP.U_A')
call search('wr_valid')
execute "normal! v$\<Esc>"
call TEqual(cavim#wave#plan('',4,4).pairs, [['/tb/dut/U_A','wr_valid'],['/tb/dut/U_A','wr_data[3:1]']], 'RHS only, constant slice, comment and duplicate')
call TEqual(cavim#wave#plan('',5,5).pairs, [['/tb/dut/U_A','indexed'],['/tb/dut/U_A','wr_data'],['/tb/dut/U_A','wrong']], 'dynamic index')
call TEqual(cavim#wave#plan('',7,7).pairs, [], 'string ignored')
execute 'edit' fnameescape(s:dir . '/top.sv')
call search('U_A(')
call TEqual(cavim#wave#plan('',2,3).pairs, [['/tb/dut','clk']], 'port actuals only')
call search('U_A\.fire')
execute "normal! v$\<Esc>"
call TEqual(cavim#wave#plan('',4,4).pairs, [['/tb/dut/U_A','fire'],['/tb/dut/U_B','fire']], 'deduplicate within instance only')
call TFalse(&modified, 'read only')
call setline(4, '    wire mix = U_B.fire;')
let s:error = ''
try
  call cavim#wave#plan('',4,4)
catch /^Wave:/
  let s:error = v:exception
endtry
call TMatch(s:error, 'selection changed', 'stale marks')
normal! 0
call search('U_B\.fire')
execute "normal! v$\<Esc>"
call TEqual(cavim#wave#plan('',4,4).pairs, [['/tb/dut/U_B','fire']], 'unsaved expression')
call TEqual(v:errmsg, '', 'no Vim errors')
call TDone('test_wave_batch')
