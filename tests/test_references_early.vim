" References asked for right after a file is opened: the whole list, or the
" word that files can be missing.  It showed those indexed by then as if they
" were all.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_early')
" The files that use the name come last, so they are indexed last.
let s:pad = map(range(400), '"  logic [7:0] pad_" . v:val . " = 8''d1 + pad_" . max([0, v:val - 1]) . ";"')
let s:files = ['gate.sv']
for s:i in range(1000)
  call writefile(['module filler_' . s:i . ' (input logic clk);'] + s:pad + ['endmodule'], s:dir . '/filler_' . s:i . '.sv')
  call add(s:files, 'filler_' . s:i . '.sv')
endfor
for s:i in range(10)
  call writefile(['module user_' . s:i . ' (input logic clk);', '  cell_gate u_gate (.clk(clk));', 'endmodule'],
        \ s:dir . '/user_' . s:i . '.sv')
  call add(s:files, 'user_' . s:i . '.sv')
endfor
call writefile(s:files, s:dir . '/design.f')
execute 'edit' fnameescape(s:dir . '/gate.sv')
let s:gate = win_getid()
call TTrue(TWaitForServer(), 'server ready')

function! s:wait(cond, ms) abort
  let l:start = reltime()
  while !a:cond() && reltimefloat(reltime(l:start)) * 1000 < a:ms
    sleep 20m
  endwhile
  return a:cond()
endfunction
function! s:users() abort
  return len(filter(getloclist(0) + getqflist(), 'v:val.text =~# "cell_gate u_gate"'))
endfunction
function! s:ask() abort
  call win_gotoid(s:gate)
  call setloclist(0, []) | call setqflist([])
  call cursor(1, 1) | call search('cell_gate')
  LspShowReferences
  call s:wait({-> s:users() > 0 || execute('messages') =~# 'can lack files'}, 20000)
  sleep 50m
  return s:users()
endfunction
messages clear
let s:found = s:ask()
let s:said = execute('messages')
call TTrue(s:found == 10 || s:said =~# 'references: the list can lack files, the project is still being indexed',
      \ 'all users, or a word that some can be missing: ' . s:found . ' ' . s:said)
" And once it is read, all of them and nothing said.
call TTrue(s:wait({-> s:ask() == 10}, 60000), 'all users')
messages clear
call TEqual(s:ask(), 10, 'all users again')
call TFalse(execute('messages') =~# 'can lack files', 'and nothing said')
call TDone('test_references_early')
