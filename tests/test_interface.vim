" :Interface — pair view and single-instance view.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('interface')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 400m

call cavim#interface#open('u_src', 'u_dst')
let s:ib = cavim#ui#find_buffer('CavimInterface')
call TTrue(s:ib > 0, 'interface buffer created')
call TTrue(cavim#ui#window_for_buffer(s:ib) > 0, 'interface window visible')
let s:lines = getbufline(s:ib, 1, '$')
call TEqual(len(s:lines), 8, 'pair table lines (header 3 + rows 3 + sep + footer)')
call TMatch(s:lines[0], 'u_src', 'header shows inst1')
call TMatch(s:lines[0], 'u_dst', 'header shows inst2')
call TMatch(s:lines[3], 'logic i_clk.*logic i_clk.*logic i_clk', 'shared clock row')
call TMatch(s:lines[4], 'logic o_data → logic s_data → logic i_data', 'data connection row with arrows')
let s:meta = getbufvar(s:ib, 'cavim_interface', {})
call TEqual(len(get(s:meta, 'row_data', [])), 3, 'row metadata count')
call TEqual(get(s:meta, 'inst1_name', ''), 'u_src', 'metadata inst1')
call TEqual(get(s:meta.row_data[1], 'inst1_port', ''), 'o_data', 'metadata row2 port')
call TEqual(get(s:meta.row_data[1], 'signal', ''), 's_data', 'metadata row2 signal')

call cavim#interface#single('u_src')
let s:sb = cavim#ui#find_buffer('CavimSingleInterface')
call TTrue(s:sb > 0, 'single interface buffer created')
let s:s = getbufline(s:sb, 1, '$')
call TEqual(len(s:s), 7, 'single table lines (header 3 + rows 2 + sep + footer)')
call TMatch(s:s[0], 'u_src.*wire.*connections', 'single header')
call TMatch(s:s[3], 'logic i_clk.*logic i_clk.*u_dst logic i_clk', 'single row 1')
call TMatch(s:s[4], 'logic o_data → logic s_data → u_dst logic i_data', 'single row 2')

call TDone('test_interface')
