" :Format keeps the layout a reader relies on (format-*, FO-*): a waiver stays
" on its code's line, a list of constants a name a line, comments in their
" column; what is too long breaks at operators and elements before a call does.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('format_layout')
execute 'edit' fnameescape(s:dir . '/layout.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))
Format
call TEqual(getline(1, '$'), readfile(s:dir . '/layout.expected'), 'the whole file')
call cavim#lsp#wait_parsed(bufnr('%'))
call TEqual(cavim#format('full', 1, line('$')), 0, 'a second :Format changes nothing')

" A range that starts with a leading comma: the comma goes behind the port
" above instead of onto a line of its own or in front of the wrong one.
execute 'edit' fnameescape(s:dir . '/ports.v')
call cavim#lsp#wait_parsed(bufnr('%'))
3Format
call TEqual(getline(1, 6), ['module ports(', '    clk,', '    rst', '   ,gnt', ');', 'input clk, rst;'],
      \ 'a range on a leading comma')
call TDone('test_format_layout')
