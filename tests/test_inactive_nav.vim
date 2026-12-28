" gd and gr on a name in an inactive `ifdef branch: its declaration in the
" module; when there is none, the message says that the code is inactive.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" The cursor on a:word of the line that has a:line.
function! s:at(line, word) abort
  call cursor(search(a:line, 'nw'), 1)
  call search('\<' . a:word . '\>', 'c', line('.'))
  messages clear
endfunction

execute 'cd' fnameescape(TCopyFixture('inactive_nav'))
edit top.sv
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))

call s:at('assert property', 'sig_a')
LspGotoDefinition
call TEqual([line('.'), col('.')], [5, 9], 'gd: the declaration')
call s:at('assert property', 'clk')
LspGotoDefinition
call TEqual([line('.'), col('.')], [2, 16], 'gd: a port')

call s:at('assert property', 'sig_a')
LspShowReferences
call TEqual(sort(map(getloclist(0), 'v:val.lnum')), [10, 5, 6], 'gr: the uses in active code')
lclose

call s:at('assert property', 'not_declared')
LspGotoDefinition
call TMatch(execute('messages'), 'symbol definition is not found: inactive code (`ifdef ASSERT_ON)', 'gd says why')
call s:at('assert property', 'not_declared')
LspShowReferences
call TMatch(execute('messages'), 'No references found: inactive code (`ifdef ASSERT_ON)', 'gr says why')
call s:at('assign sig_a', 'missing')
LspGotoDefinition
call TMatch(execute('messages'), 'symbol definition is not found\n*$', 'active code: as before')

call TDone('test_inactive_nav')
