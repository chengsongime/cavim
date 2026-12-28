" The preview of AutoFF lists its places from the top of the file down.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = TCopyFixture('autoff_dly')
execute 'edit' s:dir . '/m_dly.sv'
call TTrue(TWaitForServer(), 'server ready')
let g:cavim.test_confirms = [0]
let s:before = getline(1, '$')
call TEqual(cavim#autoff#run(cavim#lsp#buffer_uri(), search('r_count, w_count', 'n') - 1, 1), 0, 'cancelled')
let s:lines = map(filter(copy(g:cavim_last_confirm_preview), 'v:val =~# "^Before L"'), 'str2nr(matchstr(v:val, "\\d\\+"))')
call TTrue(len(s:lines) > 1, 'several places: ' . string(s:lines))
call TEqual(s:lines, sort(copy(s:lines), 'n'), 'from the top down')
call TEqual(getline(1, '$'), s:before, 'nothing changed')
call TDone('test_autoff_order')
