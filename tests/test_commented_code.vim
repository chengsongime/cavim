" :cvformat with align_commented_code: a commented-out port, signal, statement
" or connection stands in the columns of the live ones around it; prose stays.
" Without the option no comment is touched inside.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('commented_code')
execute 'edit' fnameescape(s:dir . '/fifo_wrap.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))
let s:before = getline(1, '$')
Format
call TNote(join(getline(1, '$'), "\n"))
call TEqual(getline(1, '$'), readfile(s:dir . '/fifo_wrap.expected'), 'the whole file')
call cavim#lsp#wait_parsed(bufnr('%'))
call TEqual(cavim#format('full', 1, line('$')), 0, 'a second :Format changes nothing')

" The option off, in the same Vim: the text of a comment stays as it is.
let s:toml = readfile(s:dir . '/lazyverilog.toml')
execute 'split' fnameescape(s:dir . '/lazyverilog.toml')
%substitute/^align_commented_code = true$/align_commented_code = false/
write
close
silent %delete _
call setline(1, s:before)
call cavim#lsp#wait_parsed(bufnr('%'))
Format
let s:text = map(getline(1, '$'), 'substitute(v:val, "^\\s*", "", "")')
for s:row in ['//input logic scan_en,', '//logic  old_valid;', '//dout = data;', '//.scan_en(scan_en),']
  call TTrue(index(s:text, s:row) >= 0, 'off: ' . s:row)
endfor
call TDone('test_commented_code')
