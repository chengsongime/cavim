" Undoing a change to thousands of lines (:format, a :substitute): Vim calls
" the change listener once per restored line, and the LSP client compared the
" whole buffer each time.  On OpenC910's 9,600-line ct_ifu_ibuf.v that hung
" Vim for 17 to 85 seconds (patch lsp/0008).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('trace')
let s:text = ['module big (', '    input  logic clk,', '    output logic q', ');']
      \ + map(range(8000), 'printf("logic [7:0] sig_%d;   ", v:val)') + ['assign q = clk;', 'endmodule']
call writefile(s:text, s:dir . '/big.sv')
execute 'edit' fnameescape(s:dir . '/big.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))

" What the server is told, counted on the way out.
let s:srv = cavim#lsp#functions()
let s:sent = []
let s:Send = s:srv.sendNotification
function! s:count(method, ...) abort
  call add(s:sent, a:method)
  return call(s:Send, [a:method] + a:000)
endfunction
let s:srv.sendNotification = function('s:count')

%s/\s\+$//
call listener_flush()
let s:start = reltime()
silent undo
let s:ms = reltimefloat(reltime(s:start)) * 1000
call TEqual(getline(1, '$'), s:text, 'undo restored the text')
call TTrue(s:ms < 1000, printf('undo of 8000 lines took %.0f ms', s:ms))

" The next request sees the restored text, without waiting for an idle Vim.
call setline(3, '    output logic q_renamed')
let s:r = cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri(), 'full'])
call TMatch(string(s:r.result), 'q_renamed', 'a request is answered from the text as it is now')
sleep 200m
let s:changes = len(filter(copy(s:sent), 'v:val ==# "textDocument/didChange"'))
call TTrue(s:changes >= 1, 'the server is told')
call TTrue(s:changes <= 4,
      \ 'the server is told a few times, not once per line: ' . s:changes)
call TDone('test_undo_large')
