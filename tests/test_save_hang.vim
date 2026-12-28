" :write with a server that does not answer: the file is written after 3
" seconds, not 30, and the user is told; CTRL-C does not lose the :write.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('autoarg_save')
execute 'edit' fnameescape(s:dir . '/legacy_alu.v')
call TTrue(TWaitForServer(), 'server ready')
let s:pid = job_info(cavim#lsp#server().job).process
let g:cavim_last_notify = ''
call TSignal('STOP', s:pid)

function! s:save(text) abort
  call setline(1, a:text)
  let l:start = reltime()
  write
  let l:took = reltimefloat(reltime(l:start))
  for l:i in range(100)
    if !empty(g:cavim_last_notify) | break | endif
    sleep 20m
  endfor
  return l:took
endfunction
let s:took = s:save('// first')
call TTrue(s:took < 15, 'not half a minute: ' . string(s:took))
call TEqual(readfile(s:dir . '/legacy_alu.v')[0], '// first', 'written')
call TMatch(g:cavim_last_notify, 'saved without format', 'and says so')

" CTRL-C while it waits.
let g:cavim_last_notify = ''
call job_start(['sh', '-c', 'sleep 0.6; kill -INT ' . getpid()])
let s:took = s:save('// second')
call TTrue(s:took < 2.9, 'CTRL-C ends the wait: ' . string(s:took))
call TEqual(readfile(s:dir . '/legacy_alu.v')[0], '// second', 'and the file is written')
call TFalse(&modified, 'the buffer is saved')

call TSignal('CONT', s:pid)
let g:cavim_last_notify = ''
call setline(1, '// third')
write
call TEqual(g:cavim_last_notify, '', 'an answer in time: nothing to say')

" It answers the save, with an edit, and hangs at the check of that edit.
let s:srv = cavim#lsp#functions()
let s:Rpc = s:srv.rpc_a
function! s:rpc(method, params, callback) abort
  if a:method ==# 'textDocument/willSaveWaitUntil'
    call timer_start(1, {-> call(a:callback, [{}, [{'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 0}}, 'newText': "// new\n"}], {}])})
    return 4711
  endif
  return get(a:params, 'command', '') ==# 'lazyverilog.checkEdit' ? 4712 : s:Rpc(a:method, a:params, a:callback)
endfunction
let s:srv.rpc_a = function('s:rpc')
sleep 400m
let s:took = s:save('// fourth')
call TTrue(s:took < 15, 'the check does not hold the save for half a minute: ' . string(s:took))
call TEqual(readfile(s:dir . '/legacy_alu.v')[0], '// fourth', 'written, without the edit')
call TMatch(g:cavim_last_notify, 'edit on save could not be checked (.*timed out', 'and says so')
let g:cavim_last_notify = ''
sleep 400m
call job_start(['sh', '-c', 'sleep 0.6; kill -INT ' . getpid()])
let s:took = s:save('// fifth')
call TTrue(s:took < 2.9, 'CTRL-C ends this wait too: ' . string(s:took))
call TEqual(readfile(s:dir . '/legacy_alu.v')[0], '// fifth', 'and the file is written')
let s:srv.rpc_a = s:Rpc
call TDone('test_save_hang')
