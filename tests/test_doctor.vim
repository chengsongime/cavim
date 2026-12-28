" cavim-doctor runs lazyverilog-fmt / -lint / -rtltree once on a small sample
" and checks their output, not only that they start.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" In the source tree, or in an installed bundle (scripts/el7 is not shipped).
let s:bundle = g:cv_root . '/scripts/el7/bundle'
if !isdirectory(s:bundle)
  let s:bundle = fnamemodify(resolve(exepath('cavim-doctor')), ':h:h')
endif
let s:doctor = s:bundle . '/libexec/cavim-doctor'
call TTrue(filereadable(s:doctor), 'cavim-doctor found: ' . s:doctor)
function! s:layout(tools) abort
  let l:d = tempname()
  call mkdir(l:d . '/bin', 'p')
  call mkdir(l:d . '/libexec', 'p')
  call writefile(readfile(s:doctor), l:d . '/libexec/cavim-doctor')
  call setfperm(l:d . '/libexec/cavim-doctor', 'rwxr-xr-x')
  for [l:name, l:src] in items(a:tools)
    if type(l:src) == v:t_list
      call writefile(l:src, l:d . '/bin/' . l:name)
      call setfperm(l:d . '/bin/' . l:name, 'rwxr-xr-x')
    else
      call system('ln -s ' . shellescape(l:src) . ' ' . shellescape(l:d . '/bin/' . l:name))
    endif
  endfor
  return l:d
endfunction
function! s:tool_lines(d) abort
  let l:out = systemlist(shellescape(a:d . '/libexec/cavim-doctor') . ' 2>&1')
  return filter(l:out, 'v:val =~# "lazyverilog-\\(fmt\\|lint\\|rtltree\\)"')
endfunction

" The display: asked, not only named.
let s:d = s:layout({})
for [s:answer, s:want] in items({'exit 0': '  [ok]   DISPLAY=:7 (cavim can open its window)',
      \ 'echo "No display: Send expression failed."': '  [warn] cavim cannot open its window here: the display :7 does not answer'})
  call mkdir(s:d . '/vim/bin', 'p')
  call writefile(['#!/bin/sh', s:answer], s:d . '/vim/bin/vim')
  call setfperm(s:d . '/vim/bin/vim', 'rwxr-xr-x')
  call writefile(readfile(s:bundle . '/libexec/display-check'), s:d . '/libexec/display-check')
  call setfperm(s:d . '/libexec/display-check', 'rwxr-xr-x')
  call TTrue(index(systemlist('DISPLAY=:7 ' . shellescape(s:d . '/libexec/cavim-doctor') . ' 2>&1'), s:want) >= 0, s:want)
endfor

" Tools that start but do nothing: each check fails and says so.
let s:dead = ['#!/bin/sh', 'exit 0']
let s:d = s:layout({'lazyverilog-fmt': s:dead, 'lazyverilog-lint': s:dead, 'lazyverilog-rtltree': s:dead})
let s:lines = s:tool_lines(s:d)
call TEqual(len(s:lines), 3, 'three tool checks')
call TTrue(s:lines[0] =~# '^  \[FAIL\] lazyverilog-fmt did not format the sample', 'fmt doing nothing fails: ' . s:lines[0])
call TTrue(s:lines[1] =~# '^  \[FAIL\] lazyverilog-lint gave: ', 'lint without diagnostics fails: ' . s:lines[1])
call TTrue(s:lines[2] =~# '^  \[FAIL\] lazyverilog-rtltree gave: ', 'rtltree without a hierarchy fails: ' . s:lines[2])
call TMatch(system(shellescape(s:d . '/libexec/cavim-doctor') . ' 2>&1'), 'doctor: some checks FAILED', 'overall result fails')

" The real tools (next to the server, or in the newest local bundle stage).
let s:real = executable('lazyverilog-fmt') ? fnamemodify(exepath('lazyverilog-fmt'), ':h') : ''
if empty(s:real)
  let s:stages = sort(glob(g:cv_root . '/build/stage/*/server/lazyverilog-fmt', 0, 1), {a, b -> getftime(b) - getftime(a)})
  let s:real = empty(s:stages) ? '' : fnamemodify(s:stages[0], ':h')
endif
if empty(s:real)
  call TNote('real tools: SKIPPED (no lazyverilog-fmt in PATH or build/stage)')
else
  let s:d = s:layout({'lazyverilog-fmt': s:real . '/lazyverilog-fmt', 'lazyverilog-lint': s:real . '/lazyverilog-lint',
        \ 'lazyverilog-rtltree': s:real . '/lazyverilog-rtltree'})
  call TEqual(s:tool_lines(s:d), ['  [ok]   lazyverilog-fmt formats a sample',
        \ '  [ok]   lazyverilog-lint reports an undeclared identifier',
        \ '  [ok]   lazyverilog-rtltree prints the hierarchy'], 'real tools pass: ' . s:real)
endif
" rg is checked on a sample from its stdin: no scratch
" directory to make and delete.
function! s:rg_line(rg) abort
  let l:d = s:layout({'rg': a:rg})
  return filter(systemlist(shellescape(l:d . '/libexec/cavim-doctor') . ' 2>&1'), 'v:val =~# "\\<rg \\(searches\\|gave\\)"')
endfunction
call TEqual(s:rg_line(['#!/bin/sh', 'exit 0']), ['  [FAIL] rg gave: '], 'rg finding nothing fails')
call TEqual(s:rg_line(['#!/bin/sh', 'echo "x/m.sv:2:endmodule"']), ['  [FAIL] rg gave: x/m.sv:2:endmodule'],
      \ 'rg searching somewhere else fails')
let s:rg = exepath('rg')
if empty(s:rg) && executable(g:cv_root . '/build/extras/bin/rg')
  let s:rg = g:cv_root . '/build/extras/bin/rg'
endif
if empty(s:rg)
  call TNote('real rg: SKIPPED (no rg in PATH or build/extras)')
else
  call TEqual(s:rg_line(s:rg), ['  [ok]   rg searches'], 'real rg passes: ' . s:rg)
endif
call TFalse(join(readfile(s:doctor), "\n") =~# 'rg[^\n]*"\$d"', 'the rg check uses no scratch directory')

call TMatch(join(readfile(s:bundle . '/install.sh'), "\n"),
      \ 'Optional full self-test (about 2 minutes; not run by install): cavim-selftest', 'install.sh: self-test optional')
call TFalse(join(readfile(s:bundle . '/install.sh'), "\n") =~# '\n\s*"\=\$dest/bin/cavim-selftest', 'install.sh does not run it')

call TDone('test_doctor')
