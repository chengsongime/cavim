" Thousands of changes at once (undo of a :Format): after 2000 of them the LSP
" client does not want to hear about each of the others (patch lsp/0035), and
" the server still gets every change made then and later.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = tempname()
call mkdir(s:dir, 'p')
let s:text = ['module big(input wire clk);'] + map(range(6000), 'printf("  wire [3:0] sig_%d;", v:val)') + ['endmodule']
call writefile(s:text, s:dir . '/big.sv')
execute 'edit' fnameescape(s:dir . '/big.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))

function! s:off() abort
  return count(b:LspListenerIds, 0)
endfunction
" The server's own copy: the view is empty unless its text is the same.
function! s:server_agrees() abort
  let l:start = reltime()
  while reltimefloat(reltime(l:start)) < 20
    let l:r = cavim#lsp#execute('lazyverilog.preprocessorView', [cavim#lsp#buffer_uri(), 1, join(getline(1, '$'), "\n") . "\n"])
    if l:r.ok && type(l:r.result) == v:t_dict && has_key(l:r.result, 'branches')
      return 1
    endif
    sleep 20m
  endwhile
  return 0
endfunction

call TEqual(s:off(), 0, 'listening')
%s/wire/tri0/
silent undo
call TEqual(s:off(), 1, 'not any more after thousands of changes')
call setline(3, '  tri1 other;')
call append(10, '  tri1 more;')
call TTrue(s:server_agrees(), 'the server has all of them')
call TEqual(s:off(), 0, 'listening again')
silent undo 1
call TEqual(s:off(), 1, 'and once more')
call deletebufline('%', 20, 30)
call TTrue(s:server_agrees(), 'the server has the text after undo')

" Now a small change: only its line goes out.
let s:sent = []
let s:srv = cavim#lsp#functions()
let s:Send = s:srv.sendNotification
function! s:spy(method, params) abort
  if a:method ==# 'textDocument/didChange'
    call extend(s:sent, a:params.contentChanges)
  endif
  return s:Send(a:method, a:params)
endfunction
let s:srv.sendNotification = function('s:spy')
call setline(40, '  wire last_one;')
call cavim#lsp#sync_buffer(bufnr('%'))
call TEqual(map(copy(s:sent), 'v:val.text'), ["  wire last_one;\n"], 'one line')
call TTrue(s:server_agrees(), 'and the server has it')

" It goes out by itself, too.
let s:sent = []
%s/sig/net/
silent undo
call TEqual(s:off(), 1, 'off once more')
for s:i in range(400)
  if !empty(s:sent) | break | endif
  sleep 10m
endfor
call TEqual([len(s:sent), s:off()], [1, 0], 'sent without a request, listening again')
let s:srv.sendNotification = s:Send
call TTrue(s:server_agrees(), 'the same text')

" The buffer goes while the listener is off.
%s/sig/net/
silent undo
call TEqual(s:off(), 1, 'off')
bwipeout!
call TEqual(v:errmsg, '', 'closed without an error')
call TDone('test_many_changes')
