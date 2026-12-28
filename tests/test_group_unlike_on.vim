" Test group_unlike with the macro on: the first branches are active.
let g:unlike_macro = 'A'
execute 'source' fnameescape(expand('<sfile>:p:h') . '/test_group_unlike.vim')
