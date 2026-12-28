" :Connect — whole interactive flow driven by the ui test hooks.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let g:cavim.auto_confirm = 1
let s:dir = TCopyFixture('connect')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 600m

" Pick m_top.u_mid_a.u_leaf (first match), its output o_data,
" m_top.u_mid_b.u_leaf (second) and its input i_data.  The names are not
" asked: u_leaf's o_data and i_data are wired straight through m_mid's
" o_data and i_data, so those are reused.
let g:cavim.test_selects = [0, 'o_data', 1, 'i_data']
let g:cavim.test_inputs = []
call cavim#connect#start('m_leaf', 'm_leaf')

let s:text = join(getline(1, '$'), "\n")
" u_mid_a.o_data already drives s_mid_a at the common root: that net is the
" bridge, s_link is not created, and u_mid_b reads s_mid_a.
call TTrue(s:text !~# 'leaf_data', 'no new wire or port beside the existing ones')
call TMatch(s:text, '\.o_data\s*(s_mid_a)', 'source side keeps s_mid_a')
call TMatch(s:text, 'u_mid_b\_.\{-}\.i_data\s*(s_mid_a)', 'destination side connected to s_mid_a')
call TMatch(s:text, '\.i_data\s*(i_data)', 'unrelated instance port preserved')
call TMatch(execute('messages'), 'Connect: applied', 'connect flow reported success')
call TEqual(empty(g:cavim.test_inputs), 1, 'all scripted inputs consumed')
call TEqual(len(g:cavim.test_selects), 0, 'all scripted selects consumed')

call TDone('test_connect')
