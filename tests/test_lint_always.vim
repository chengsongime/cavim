" The rules on = / <= and on latches cover a plain always @(...), also with
" no_raw_always off; and a rule turned on in lazyverilog.toml reaches the open
" file when it is saved, in a project without a filelist too.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('lint_always')
execute 'cd' fnameescape(s:dir)
execute 'edit' s:dir . '/style.v'
call TTrue(TWaitForServer(), 'server ready')
let s:style = bufnr('%')
call cavim#lsp#wait_parsed(s:style)

function! s:rows() abort
  let l:rows = map(getqflist(), 'v:val.lnum . ": " . v:val.text')
  call TNote(join(l:rows, "\n"))
  return l:rows
endfunction

CvLint
call TEqual(filter(s:rows(), 'v:val =~# "always @"'), [], 'the rules are off')
call TEqual(cavim#ui#status_diag(), '', 'no marks')
cclose

execute 'split' fnameescape(s:dir . '/lazyverilog.toml')
%substitute/^\(blocking_nonblocking_assignments\|latch_inference_detection\) = false$/\1 = true/
write
close
call TEqual(bufnr('%'), s:style, 'back in the Verilog file')
let s:diag = ''
for s:i in range(100)
  let s:diag = cavim#ui#status_diag()
  if s:diag =~# 'W:3' | break | endif
  sleep 100m
endfor
call TMatch(s:diag, 'W:3', 'three marks without an edit of the file')
call TFalse(&modified, 'buffer untouched')

CvLint
let s:rows = s:rows()
call TEqual(len(filter(copy(s:rows), 'v:val =~# "^15: .*always @(posedge \\.\\.\\.) should use nonblocking"')), 1, 'the = of a register')
call TEqual(len(filter(copy(s:rows), 'v:val =~# "^18: .*always @(\\*) block may infer a latch"')), 1, 'the latch')
call TEqual(len(filter(copy(s:rows), 'v:val =~# "^24: .*always @(\\*) should use blocking"')), 1, 'the <= of logic')
" ([case-default] on the last block is the compiler's, not one of these rules.)
call TEqual(len(filter(copy(s:rows), 'v:val =~# "\\[statement\\]"')), 3, 'no other rule: the complete block is fine')
call TDone('test_lint_always')
