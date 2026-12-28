" :Lint and :LintAll from the quickfix window, a tree or a preview are about the
" last RTL window; the server knows no file of that name, and the answer was "no
" violations found" and an empty list.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('lint_all')
execute 'cd' fnameescape(s:dir)
edit m_top.sv
call TTrue(TWaitForServer(), 'server ready')
let g:cv_test_n = 0
function! s:entries() abort
  return map(getqflist(), '[bufname(v:val.bufnr), v:val.lnum, v:val.text]')
endfunction

for s:cmd in ['Lint', 'LintAll']
  1wincmd w
  silent execute s:cmd
  let s:want = s:entries()
  call TTrue(!empty(s:want), s:cmd . ' finds something')
  copen
  silent execute s:cmd
  call TEqual(s:entries(), s:want, s:cmd . ' from the quickfix window: the same')
  call TEqual(&buftype, 'quickfix', 'the focus stays')
endfor

" Two RTL windows: the one the user came from.
1wincmd w
split m_sub.sv
silent Lint
let s:sub = s:entries()
2wincmd w
silent Lint
call TTrue(s:entries() !=# s:sub, 'another file, another list')
let s:top = s:entries()
1wincmd w
copen
silent Lint
call TEqual(s:entries(), s:sub, 'of the last window')
wincmd p
2wincmd w
copen
silent Lint
call TEqual(s:entries(), s:top, 'and of the other one')

" No RTL window: it says so, and the list stays.
enew
only
setlocal filetype=text
messages clear
Lint
call TEqual(s:entries(), s:top, 'the list stays')
call TMatch(execute('messages'), 'Lint: this window is not a Verilog/SystemVerilog buffer; run it from an RTL source window', 'the reason')
call TTrue(execute('messages') !~# 'no violations', 'not "no violations found"')
file notes.txt
LintAll
call TMatch(execute('messages'), 'LintAll: notes.txt is not a Verilog', 'LintAll, too')
call TDone()
