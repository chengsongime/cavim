" The instances that one macro makes are one line of the report: where the
" macro is, its name, how many.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_buffer')
execute 'edit' fnameescape(s:d . '/unit.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1]})
messages clear
CvUpdate UNIT
let s:left = filter(split(execute('messages'), "\n"), 'v:val =~# "def\\.vh"')
call TEqual(len(s:left), 1, 'one line for the macro')
call TMatch(join(s:left), 'def\.vh:[23]  2 instances (u_buf_4, \.\.\.) (4 copies): written by macro `BUFFER, edit the macro', 'place, count, name')
call TEqual(readfile(s:d . '/top.sv')[12:13], ['        .q_o   (r),', '        .en_i  ()'], 'the written instance is updated')
call TDone('test_update_buffer')
