" *.f: a list of Verilog files is no Fortran.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
filetype plugin on
let s:dir = tempname()
call mkdir(s:dir)
function! s:type(name, lines) abort
  call writefile(a:lines, s:dir . '/' . a:name)
  execute 'edit' fnameescape(s:dir . '/' . a:name)
  return &filetype
endfunction
for [s:n, s:l] in [['incdir', ['+incdir+rtl', 'a.sv']], ['remark', ['// all', '', 'rtl/a.v']], ['option', ['-f other.f']], ['var', ['$ROOT/rtl/a.sv // top']],
      \ ['hash', ['# all', 'a.svh']], ['define', ['+define+A=1']], ['only', ['// to be filled']], ['empty', []]]
  call TEqual(s:type(s:n . '.f', s:l), 'filelist', s:n . ': a filelist')
endfor
call TEqual(&commentstring, '// %s', 'its comments')
execute 'edit' fnameescape(s:dir . '/new.f')
call TEqual(&filetype, 'filelist', 'a new one')
call TEqual(s:type('main.f', ['      PROGRAM MAIN', '      END']), 'fortran', 'a Fortran program')
call TEqual(s:type('sub.f', ['C     SUBROUTINE', '      INTEGER A']), 'fortran', 'one that starts with a comment')
call TDone('test_filelist_type')
