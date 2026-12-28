" CvConnect takes paths from the module the cursor is in, as CvConnectGroup does.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('connect')
execute 'edit' fnameescape(s:dir . '/m_top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
for s:i in range(100)
  let s:info = cavim#lsp#execute('lazyverilog.connectInfo', [s:uri, 'lazy'])
  if s:info.ok && type(s:info.result) == v:t_dict && has_key(get(s:info.result, 'modules', {}), 'm_leaf')
    break
  endif
  sleep 100m
endfor
call cursor(search('u_mid_a'), 1)
call cavim#config_set({'test_selects': [], 'test_inputs': [''], 'test_confirms': []})
messages clear
Connect u_mid_a.u_leaf.o_data u_mid_b.u_leaf.i_data
call TMatch(execute('messages'), 'Connect route: m_top\.u_mid_a\.u_leaf\.o_data -> m_top\.u_mid_b\.u_leaf\.i_data', 'from the module of the cursor')
messages clear
Connect u_none.u_leaf.o_data u_mid_b.u_leaf.i_data
call TMatch(execute('messages'), 'm_top\.u_none', 'an instance that is not there: its full path in the message')
call TTrue(!&modified, 'nothing written')
call TDone('test_connect_relative')
