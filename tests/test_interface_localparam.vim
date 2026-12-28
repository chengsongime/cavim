" A localparam in the parameter list (common_cells: CntWidth) was a row of the
" Interface tables, and C connected it: an instance has no such port.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = TCopyFixture('interface_localparam')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
call TTrue(cavim#lsp#wait_parsed(bufnr('%')), 'parsed')

for [s:what, s:name] in [['pair', 'CavimInterface'], ['single', 'CavimSingleInterface']]
  if s:what ==# 'pair'
    call cavim#interface#open('u_a', 'u_b')
  else
    call cavim#interface#single('u_b')
  endif
  let s:lines = getbufline(cavim#ui#find_buffer(s:name), 1, '$')
  call TEqual(len(filter(copy(s:lines), 'v:val =~# "^\\s*\\d\\+  |"')), s:what ==# 'pair' ? 3 : 2,
        \ s:what . ': rows are ports only: ' . string(s:lines))
  call TTrue(match(s:lines, 'CntWidth *|\|int unsigned *CntWidth') < 0, s:what . ': no localparam: ' . string(s:lines))
  call TTrue(match(s:lines, 'parameters  u_b: Width (int unsigned)') >= 0, s:what . ': what an instance can set')
endfor
call TDone('test_interface_localparam')
