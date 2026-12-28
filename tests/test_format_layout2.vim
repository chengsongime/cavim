" :Format, part two: an expression written over
" lines breaks at its operators before a call does, also inside a cast; a
" comment too long for its list's column leaves alone; a pattern's closer stays
" with the element a comment names; variables a name a line stay so.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('format_layout2')
execute 'edit' fnameescape(s:dir . '/layout.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))
Format
call TEqual(getline(1, '$'), readfile(s:dir . '/layout.expected'), 'the whole file')
call cavim#lsp#wait_parsed(bufnr('%'))
call TEqual(cavim#format('full', 1, line('$')), 0, 'a second :Format changes nothing')
call TDone('test_format_layout2')
