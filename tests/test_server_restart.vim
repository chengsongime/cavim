" After a crash of the server, or :LspServer restart, every loaded buffer is
" open in the new server, whatever its 'filetype': one server is for verilog
" and systemverilog.  Buffers opened before the crash stayed dead.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('server_restart')
function! s:edit(name) abort
  execute 'edit' fnameescape(s:dir . '/' . a:name)
  return bufnr('%')
endfunction
" Whether the server has the buffer as it is now: a module added in the buffer
" alone is in its symbols.
let s:nr = 0
function! s:open_there(name) abort
  execute 'buffer' bufnr(s:dir . '/' . a:name)
  let s:nr += 1
  call append('$', ['module probe_' . s:nr . ';', 'endmodule'])
  for l:i in range(100)
    let l:reply = cavim#lsp#rpc('textDocument/documentSymbol', {'textDocument': {'uri': cavim#lsp#buffer_uri()}})
    if string(get(l:reply, 'result', '')) =~# 'probe_' . s:nr . '\>'
      return 1
    endif
    sleep 50m
  endfor
  return 0
endfunction
function! s:kill() abort
  call job_stop(cavim#lsp#server().job, 'kill')
  for l:i in range(200)
    if !cavim#lsp#server().running | return 1 | endif
    sleep 20m
  endfor
  return 0
endfunction

call s:edit('leaf.v')
call TTrue(TWaitForServer(), 'server ready')
call s:edit('sub.sv')
call s:edit('top.sv')
for s:name in ['leaf.v', 'sub.sv', 'top.sv']
  call TTrue(s:open_there(s:name), 'before: ' . s:name)
endfor

" A crash; opening another file starts a server for all of them.
call TTrue(s:kill(), 'the server is gone')
call TEqual(&modified, 1, 'the change stays')
call s:edit('late.sv')
call TTrue(TWaitForServer(), 'a new server')
" autocmd_delete() with a "cmd" added one: a buffer was opened twice.
call TEqual(filter(autocmd_get({'group': 'LSPBufferAutocmds'}), 'v:val.event ==# "User"'), [], 'each buffer once')
for s:name in ['leaf.v', 'sub.sv', 'top.sv', 'late.sv']
  call TTrue(s:open_there(s:name), 'after a crash: ' . s:name)
endfor
" Edits after that reach it, too.
buffer leaf.v
call setline(1, 'module leaf_two (')
call cavim#lsp#sync_buffer(bufnr('%'))
let s:text = string(cavim#lsp#rpc('textDocument/documentSymbol', {'textDocument': {'uri': cavim#lsp#buffer_uri()}}))
for s:i in range(100)
  if s:text =~# 'leaf_two' | break | endif
  sleep 50m
  let s:text = string(cavim#lsp#rpc('textDocument/documentSymbol', {'textDocument': {'uri': cavim#lsp#buffer_uri()}}))
endfor
call TMatch(s:text, 'leaf_two', 'changes are sent once more')

" Reading a file again starts it, too.
buffer top.sv
call TTrue(s:kill(), 'the server is gone again')
edit!
call TTrue(TWaitForServer(), ':edit! starts a server')
for s:name in ['leaf.v', 'top.sv']
  call TTrue(s:open_there(s:name), 'after :edit!: ' . s:name)
endfor

" Asked for: the buffers of the other file type come along.
buffer top.sv
let s:old = job_info(cavim#lsp#server().job).process
LspServer restart
for s:i in range(300)
  if cavim#lsp#server().ready && job_info(cavim#lsp#server().job).process != s:old | break | endif
  sleep 50m
endfor
call TTrue(cavim#lsp#server().ready, 'restarted')
for s:name in ['leaf.v', 'sub.sv', 'top.sv', 'late.sv']
  call TTrue(s:open_there(s:name), 'after :LspServer restart: ' . s:name)
endfor
call TDone('test_server_restart')
