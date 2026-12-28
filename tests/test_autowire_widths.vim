" AutoWire: the width of a sum, and of a net whose driver does not tell it.
" No declaration is narrower than meant without a note.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('autowire_widths')
execute 'edit' fnameescape(s:dir . '/widths.v')
call TTrue(TWaitForServer(), 'server ready')
call cursor(search('assign flags', 'n'), 1)
call TEqual(cavim#codeaction#autowire(), 1, 'autowire applied changes')

" The declaration of a net, with single spaces.
function! s:decl(name) abort
  let l:line = getline(search('^\s*wire\>.*\<' . a:name . ';', 'nw'))
  return substitute(cavim#ui#trim(l:line), '\s\+', ' ', 'g')
endfunction

call TEqual(s:decl('flags'), 'wire [2:0] flags;', 'four flags are counted')
call TEqual(s:decl('cnt'), 'wire [2:0] cnt;', 'what the function returns')
call TEqual(s:decl('sum'), 'wire [7:0] sum; // TODO: width of a sum, check (up to [8:0])', 'the carry is named')
call TEqual(s:decl('next'), 'wire [7:0] next;', 'as wide as the counter')
call TEqual(s:decl('cfg'), 'wire [4:0] cfg; // TODO: width unknown, check (as it is read)', 'what reads it')
call TEqual(s:decl('en'), 'wire [0:0] en;', 'one bit that is indexed')

call TDone('test_autowire_widths')
