execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('wave_fsm')
execute 'edit' fnameescape(s:dir . '/dual.sv')
call TTrue(TWaitForServer(), 'LSP ready')
sleep 600m
call search('case (wr_cur_st)')
let s:pos = getpos('.')
call TEqual(cavim#cmdline#translate('cvwavefsm'), 'CvWaveFsm', 'alias')
call cavim#config_set({'eda': {'wave_scope': {'DUAL':'/tb/dut'}}, 'test_selects': [-1,0,1]})
call TEqual(cavim#wave#fsm_plan(''), {}, 'cancel')
call TEqual(g:cavim_last_select, ['DUAL.read_q <- DUAL.read_d','DUAL.wr_cur_st <- DUAL.wr_nxt_st'], 'two machines, no counter')
let s:rd = cavim#wave#fsm_plan('')
let s:wr = cavim#wave#fsm_plan('')
call TFalse(s:wr.partial || s:rd.partial, 'complete elaboration')
call TEqual(sort(copy(s:rd.pairs)), map(sort(['read_q','read_d','rd_clk','rd_reset','rd_req','rd_done']), '["/tb/dut",v:val]'), 'synchronous reset and ternary')
call TEqual(sort(copy(s:wr.pairs)), map(sort(['wr_cur_st','wr_nxt_st','wr_clk','wr_rst_n','wr_valid','wr_ready']), '["/tb/dut",v:val]'), 'asynchronous reset, exclude output guards')
call TEqual(cavim#wave#fsm_plan('wr_cur_st').pairs, s:wr.pairs, 'current name')
call TEqual(cavim#wave#fsm_plan('DUAL.read_d').pairs, s:rd.pairs, 'exact next path')
let s:msg = ''
try
  call cavim#wave#fsm_plan('count')
catch /^Wave:/
  let s:msg = v:exception
endtry
call TMatch(s:msg, 'no matching', 'no fallback to a different machine')
call TEqual(getpos('.'), s:pos, 'no movement')
call TFalse(&modified, 'read only')
call setline(search('if (wr_valid)'), '                if (wr_debug) wr_nxt_st = BUSY;')
let s:changed = cavim#wave#fsm_plan('wr_cur_st')
call TTrue(index(s:changed.pairs, ['/tb/dut','wr_debug']) >= 0, 'live guard')
call TEqual(index(s:changed.pairs, ['/tb/dut','wr_valid']), -1, 'old guard removed')
call TEqual(v:errmsg, '', 'no Vim errors')
call TDone('test_wave_fsm')
