" :CvConnect right after a file is opened: a module that is not read yet is not
" "not found", the project is still being indexed.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('connect_recursion_text')
" The modules asked for come last, so they are indexed last.
let s:pad = map(range(400), '"  logic [7:0] pad_" . v:val . " = 8''d1 + pad_" . max([0, v:val - 1]) . ";"')
let s:files = ['top.sv']
for s:i in range(1000)
  call writefile(['module filler_' . s:i . ' (input logic clk);'] + s:pad + ['endmodule'], s:dir . '/filler_' . s:i . '.sv')
  call add(s:files, 'filler_' . s:i . '.sv')
endfor
call writefile(s:files + ['leaf.sv', 'broken.sv'], s:dir . '/design.f')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')

function! s:connect(to) abort
  call cavim#config_set({'test_selects': [], 'test_confirms': [], 'test_inputs': []})
  messages clear
  execute 'Connect src' a:to
  return execute('messages')
endfunction

let s:first = s:connect('last_bit')
let s:early = 0
let s:wrong = []
for s:i in range(600)
  let s:said = s:i ? s:connect('last_bit') : s:first
  if s:said =~# 'still being indexed'
    let s:early += 1
  elseif s:said =~# "module '\\w*' not found"
    call add(s:wrong, s:said)
  else
    break
  endif
  sleep 50m
endfor
call TTrue(s:early > 0, 'asked while the project was read: ' . s:first)
call TEqual(s:wrong, [], 'never "not found" for a module of the project')
call TFalse(s:said =~# 'not found\|still being indexed', 'found once it is read: ' . s:said)
call TMatch(s:connect('no_such'), "module 'no_such' not found", 'one that does not exist is')
call TDone('test_connect_indexing')
