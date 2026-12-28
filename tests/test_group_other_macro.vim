" Test group_twice with the macro of the first branches on: the other ones are active.
let g:twice_macro = 'A'
execute 'source' fnameescape(expand('<sfile>:p:h') . '/test_group_twice.vim')
