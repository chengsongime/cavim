" With [design].top the generate blocks of a module outside of that top are not
" elaborated: :cvlint and :cvlintall do not call such a testbench clean.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200

let s:dir = TCopyFixture('lint_outside')
execute 'cd' fnameescape(s:dir)
let s:note = 'tb (tb\.sv:2) outside of \[design\]\.top: generate blocks not checked'

function! s:run(command) abort
  messages clear
  execute a:command
  return execute('messages')
endfunction

execute 'edit' s:dir . '/tb.sv'
call TTrue(TWaitForServer(), 'server ready')
let s:all = 'LintAll: no violations found in what was checked; 1 module outside of \[design\]\.top only partly checked\n*$'
for s:command in ['CvLint', 'CvLintAll']
  call TMatch(s:run(s:command), s:command ==# 'CvLint' ? 'no violations found in what was checked; ' . s:note : s:all, s:command . ' in the testbench')
  call TEqual(getqflist(), [], s:command . ': no finding')
endfor
" The design itself is checked, and the whole project is not.
execute 'edit' s:dir . '/top.sv'
let s:said = s:run('CvLint')
call TMatch(s:said, 'Lint: no violations found\n*$', 'the top is clean')
call TMatch(s:run('CvLintAll'), s:all, 'CvLintAll from the top')

" Neither is what only the testbench has, here in a file that it includes.
let s:dir = TCopyFixture('lint_outside_below')
execute 'cd' fnameescape(s:dir)
execute 'edit' s:dir . '/bench.sv'
call TTrue(TWaitForServer(), 'server ready for the second project')
call TMatch(s:run('CvLint'), 'no violations found in what was checked; driver (driver\.svh:1) outside of \[design\]\.top: '
      \ . 'generate blocks and several drivers of a signal not checked', 'CvLint in a testbench without generate blocks')
call TMatch(s:run('CvLintAll'), s:all, 'CvLintAll there')

" An instance of a module that is in no file is wrong in a testbench, too.
let s:dir = TCopyFixture('lint_outside_gone')
execute 'cd' fnameescape(s:dir)
execute 'edit' s:dir . '/tb.sv'
call TTrue(TWaitForServer(), 'server ready for the third project')
for s:command in ['CvLint', 'CvLintAll']
  call TMatch(s:run(s:command), 'Lint\(All\)\=: 1 violation(s)', s:command . ': the instance without a module')
  call TEqual(map(getqflist(), '[fnamemodify(bufname(v:val.bufnr), ":t"), v:val.lnum]'), [['tb.sv', 3]], s:command . ': its place')
  call TMatch(get(getqflist(), 0, {'text': ''}).text, "unknown module 'gone'", s:command . ': its name')
endfor

call TDone('test_lint_outside')
