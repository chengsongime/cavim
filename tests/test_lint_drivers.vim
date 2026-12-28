" :cvlint and :cvlintall report a signal with several drivers, and take the field
" names of an assignment pattern in a port connection for what they are, not for
" implicit nets (both found on OpenHW CVA5).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('lint_drivers')
execute 'cd' fnameescape(s:dir)
execute 'edit' s:dir . '/drv_top.sv'
call TTrue(TWaitForServer(), 'server ready')

function! s:rows() abort
  let l:rows = map(getqflist(), 'bufname(v:val.bufnr) . ":" . v:val.lnum . ": " . v:val.text')
  call TNote(join(l:rows, "\n"))
  return l:rows
endfunction

for s:command in ['CvLint', 'CvLintAll']
  execute s:command
  let s:rows = s:rows()
  call TEqual(len(filter(copy(s:rows), 'v:val =~# "^drv_top\\.sv:14: .*two_ff.*always_ff"')), 1,
        \ s:command . ': two always_ff of one signal')
  call TEqual(len(filter(copy(s:rows), 'v:val =~# "^drv_top\\.sv:16: .*multiple continuous.*two_assign"')), 1,
        \ s:command . ': two assigns of one signal')
  call TEqual(filter(copy(s:rows), 'v:val =~# "implicit net"'), [], s:command . ': no implicit net')
  call TEqual(len(s:rows), 2, s:command . ': nothing else')
endfor

" With the second drivers gone there is nothing to report, before a save.
call setline(14, '')
call setline(16, '')
CvLintAll
call TEqual(s:rows(), [], 'nothing left after the edit')

call TDone('test_lint_drivers')
