" A single source line in m_mid represents two distinct paths through m_top.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('connect')
execute 'edit' fnameescape(s:dir . '/m_mid.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
for s:i in range(100)
  let s:info = cavim#lsp#execute('lazyverilog.connectInfo', [s:uri, 'lazy'])
  if s:info.ok && type(s:info.result) == v:t_dict && has_key(get(s:info.result, 'modules', {}), 'm_top')
    break
  endif
  sleep 100m
endfor
call cursor(9, 12)
call cavim#config_set({'test_selects': [1], 'test_inputs': [''], 'test_confirms': []})
messages clear
Connect m_top.u_mid_a.u_leaf.i_data
call TEqual(g:cavim.test_selects, [], 'choose which m_mid')
call TMatch(execute('messages'), 'Connect route: m_top\.u_mid_b\.u_leaf\.o_data -> m_top\.u_mid_a\.u_leaf\.i_data', 'chosen parent path')
call TTrue(!&modified, 'cancel before wire entry')
call setline(9, getline(9) . ' // .o_data(other)')
call cursor(9, 30)
messages clear
Connect m_top.u_mid_a.u_leaf.i_data
call TMatch(execute('messages'), 'not on a .port', 'ignore commented-out connection')
call TDone('test_connect_cursor')
