" Implicit project, case 'sub' (see test_implicit.vim).
let g:cv_implicit_case = 'sub'
execute 'source' fnameescape(expand('<sfile>:p:h') . '/test_implicit.vim')
