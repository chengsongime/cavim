" A header with an include guard and a typedef outside a package,
" included by every file.  The second file gets no text from it, but it does
" get the typedef: no error is invented, and no command refuses because of one.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_header')
let s:top = s:d . '/top.sv'
execute 'edit' fnameescape(s:d . '/m2.sv')
call TTrue(TWaitForServer(), 'server ready')
messages clear
LintAll
call TEqual(filter(getqflist(), 'v:val.valid'), [], 'nothing to report')
call append(3, '    input  logic en,')
call cavim#config_set({'test_selects': [], 'test_confirms': [1]})
CvUpdate m2
call TEqual([g:cavim.test_selects, g:cavim.test_confirms], [[], []], 'all answers used')
call TMatch(join(readfile(s:top), "\n"), 'm2 u_2 (\_[^;]*\.en *()', 'the new port is there')
call TTrue(execute('messages') !~? 'incomplete\|undeclared', 'no error in the way')
call TDone('test_update_header')
