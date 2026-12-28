" :Inst of a module that is compiled out, or of none: the reason, and the text
" is as it was.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('inst_absent')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  if index(cavim#inst#modules(), 'KID') >= 0 | break | endif
  sleep 100m
endfor
let s:text = getline(1, '$')

function! s:try(lnum, module, reason, what) abort
  call cursor(a:lnum, 1)
  messages clear
  execute 'Inst' a:module
  call TMatch(execute('messages'), a:reason, a:what)
  call TEqual(getline(1, '$'), s:text, a:what . ': text as it was')
  call TEqual(line('.'), a:lnum, a:what . ': cursor too')
endfunction
call s:try(3, 'TCU', 'TCU is in code that is inactive .*: it needs `WITH_TCU defined (kid.sv:4)', 'compiled out, blank line')
call s:try(2, 'TCU', 'it needs `WITH_TCU defined', 'compiled out, below a line')
call s:try(3, 'NONE', 'no file of the project declares module NONE', 'no such module')

" A module without ports is a complete instance.
Inst EMPTY
call TEqual(getline(3), '  EMPTY U_EMPTY ();', 'a module without ports stays')
call TMatch(execute('messages'), 'found no ports for EMPTY', 'and it says so')
silent undo
call setline(3, '')
call cursor(3, 1)
Inst KID
call TTrue(search('\.i_a\s*(i_a\s*)', 'n') > 0, 'a module that is there is expanded')

" Below an unfinished line there is no instance: the reason, not an empty one.
silent undo
call setline(3, ['  EMPTY', '', '  KID', ''])
let s:text = getline(1, '$')
call s:try(4, 'KID', 'the text above does not parse (expected.*, line 3), complete it first', 'unfinished line above')
" The name of the module typed before the command is not such a line.
call setline(3, '')
call cursor(5, 1)
Inst KID
call TMatch(getline(5), '^  KID U_KID', 'the typed name becomes the instance')
call TEqual(count(getline(1, '$'), '  KID'), 0, 'and is there once')
call TDone('test_inst_absent')
