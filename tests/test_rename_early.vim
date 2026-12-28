" A rename right after a file is opened waits until the whole project is
" indexed: it changed only the files indexed by then, and said nothing.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_early')
" The files that use the name come last, so they are indexed last.
let s:pad = map(range(400), '"  logic [7:0] pad_" . v:val . " = 8''d1 + pad_" . max([0, v:val - 1]) . ";"')
let s:filler = []
for s:i in range(1500)
  call writefile(['module filler_' . s:i . ' (input logic clk);'] + s:pad + ['endmodule'], s:dir . '/filler_' . s:i . '.sv')
  call add(s:filler, 'filler_' . s:i . '.sv')
endfor
let s:files = []
for s:i in range(10)
  call writefile(['module user_' . s:i . ' (input logic clk);', '  cell_gate u_gate (.clk(clk));', 'endmodule'],
        \ s:dir . '/user_' . s:i . '.sv')
  call add(s:files, 'user_' . s:i . '.sv')
endfor
call writefile(['gate.sv'] + s:filler + s:files, s:dir . '/design.f')
execute 'edit' fnameescape(s:dir . '/gate.sv')
call TTrue(TWaitForServer(), 'server ready')
call cursor(1, 1) | call search('cell_gate')
messages clear
LspRename cell_gate_x
silent wall
let s:left = 0
for s:name in s:files
  let s:left += join(readfile(s:dir . '/' . s:name), "\n") !~# 'cell_gate_x u_gate'
endfor
call TEqual(s:left, 0, 'files left with the old name: ' . execute('messages'))
call TDone('test_rename_early')
