" Parameters are not port rows in the Interface tables; they
" are listed on their own line under the table.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('interface_param')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 400m

call cavim#interface#open('u_src', 'u_dst')
let s:ib = cavim#ui#find_buffer('CavimInterface')
let s:lines = getbufline(s:ib, 1, '$')
let s:rows = filter(copy(s:lines), 'v:val =~# "^\\s*\\d\\+  |"')
call TEqual(len(s:rows), 3, 'pair: 3 port rows (i_clk, data, o_q), no parameter rows: ' . string(s:lines))
call TTrue(empty(filter(copy(s:rows), 'v:val =~# "W_DIV\\|DEPTH\\|int W\\>"')), 'pair: no parameter in the rows')
call TTrue(index(s:lines, '      parameters  u_src: W (int)') >= 0, 'pair: u_src parameters line')
call TTrue(index(s:lines, '      parameters  u_dst: W_DIV (int), DEPTH (int)') >= 0, 'pair: u_dst parameters line')
call TMatch(s:lines[-1], 'C: connect', 'pair: key line still last')
call TEqual(len(getbufvar(s:ib, 'cavim_interface').row_data), 3, 'pair: row data matches the rows (D/C row numbers)')
let s:hl = map(getmatches(cavim#ui#window_for_buffer(s:ib)), 'v:val.group')
call TTrue(index(s:hl, 'CavimInterfaceSub') >= 0, 'pair: highlighted')

call cavim#interface#single('u_dst')
let s:sb = cavim#ui#find_buffer('CavimSingleInterface')
let s:s = getbufline(s:sb, 1, '$')
let s:rows = filter(copy(s:s), 'v:val =~# "^\\s*\\d\\+  |"')
call TEqual(len(s:rows), 3, 'single: 3 port rows: ' . string(s:s))
call TMatch(s:rows[0], 'i_clk', 'single: first row is the first port')
call TTrue(index(s:s, '      parameters  u_dst: W_DIV (int), DEPTH (int)') >= 0, 'single: parameters line')
call TEqual(s:s[-1], ' q:quit', 'single: key line last')

call TDone('test_interface_param')
