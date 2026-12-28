" A rename as soon as a file is open waits for its text to be read: the server
" knew no name at the cursor then.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_early')
execute 'edit' fnameescape(s:dir . '/gate.sv')
call TTrue(TWaitForServer(), 'server ready')
" Large files of no project's filelist: nothing has read them before.
let s:body = map(range(30000), '"  logic [7:0] pad_" . v:val . " = 8''d1 + pad_" . max([0, v:val - 1]) . ";"')
for s:i in range(4)
  let s:file = s:dir . '/large_' . s:i . '.sv'
  call writefile(['module large_' . s:i . ' (input logic clk);', '  logic early;', '  assign early = clk;'] + s:body + ['endmodule'], s:file)
  execute 'edit' fnameescape(s:file)
  call cursor(2, 9)
  let s:reply = cavim#lsp#rpc('textDocument/prepareRename',
        \ {'textDocument': {'uri': cavim#lsp#buffer_uri()}, 'position': {'line': 1, 'character': 9}})
  call TEqual(type(s:reply.result) == v:t_dict ? s:reply.result.placeholder : '', 'early', 'the name at the cursor')
  messages clear
  LspRename late
  call TEqual(getline(2, 3), ['  logic late;', '  assign late = clk;'], 'renamed at once: ' . execute('messages'))
endfor
call TDone('test_rename_opened')
