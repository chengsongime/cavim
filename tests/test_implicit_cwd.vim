" Implicit project, case 'cwd' (see test_implicit.vim).
let g:cv_implicit_case = 'cwd'
execute 'source' fnameescape(expand('<sfile>:p:h') . '/test_implicit.vim')
