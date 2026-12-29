" :wall over many changed files: the files share one wait for
" the server, and hidden buffers do not make it work for their shading.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('autoarg_save')
for s:i in range(1, 4)
  call writefile(['module m' . s:i . ';', '`ifdef A', '    wire a;', '`endif', 'endmodule'], s:dir . '/m' . s:i . '.sv')
endfor
execute 'edit' fnameescape(s:dir . '/m1.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(2, 4)
  execute 'edit' fnameescape(s:dir . '/m' . s:i . '.sv')
endfor
for s:i in range(200)
  if cavim#lsp#parsed(bufnr('%')) && !empty(prop_list(3)) | break | endif
  sleep 20m
endfor
call TTrue(!empty(prop_list(3)), 'the shown file is shaded')

" ---- a change in all of them: only the shown one is asked about ----------
let s:log = s:dir . '/channel.log'
call ch_logfile(s:log, 'w')
for s:i in range(1, 4)
  let s:b = bufnr(s:dir . '/m' . s:i . '.sv')
  call setbufline(s:b, 3, '    wire b;')
  call cavim#preproc#schedule(s:b)
endfor
for s:i in range(200)
  let s:asked = filter(readfile(s:log), 'v:val =~# "preprocessorView"')
  if !empty(s:asked) | break | endif
  sleep 20m
endfor
sleep 100m
let s:asked = filter(readfile(s:log), 'v:val =~# "preprocessorView"')
call ch_logfile('')
call TEqual(len(s:asked), 1, 'one question')
call TMatch(get(s:asked, 0, ''), 'm4\.sv', 'about the shown file')
execute 'buffer' bufnr(s:dir . '/m2.sv')
for s:i in range(200)
  if !empty(prop_list(3)) | break | endif
  sleep 20m
endfor
call TTrue(!empty(prop_list(3)), 'a hidden one is shaded when it is shown')

" ---- a server that does not answer: three seconds in all, not for each ----
let s:pid = job_info(cavim#lsp#server().job).process
let g:cavim_last_notify = ''
sleep 400m
call TSignal('STOP', s:pid)
" On a slow disk, too: half a second for each file.
autocmd BufWritePost *.sv call system('sleep 0.5')
let s:start = reltime()
wall
let s:took = reltimefloat(reltime(s:start)) - 2
autocmd! BufWritePost *.sv
call TSignal('CONT', s:pid)
call TTrue(s:took < 6, 'one wait: ' . string(s:took))
for s:i in range(1, 4)
  call TEqual(readfile(s:dir . '/m' . s:i . '.sv')[2], '    wire b;', 'm' . s:i . ' written')
endfor
for s:i in range(100)
  if !empty(g:cavim_last_notify) | break | endif
  sleep 20m
endfor
call TMatch(g:cavim_last_notify, 'saved without format', 'and says so')

" ---- a busy server that answers each of many files: all get what it says ----
let g:cavim_last_notify = ''
sleep 400m
let s:srv = cavim#lsp#functions()
let s:Rpc = s:srv.rpc_a
let s:saves = 0
function! s:rpc(method, params, callback) abort
  if a:method !=# 'textDocument/willSaveWaitUntil'
    return s:Rpc(a:method, a:params, a:callback)
  endif
  let s:saves += 1
  call timer_start(120, {-> call(a:callback, [{}, [{'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 0}}, 'newText': "// saved\n"}], {}])})
  return 4711
endfunction
for s:i in range(5, 40)
  call writefile(['module m' . s:i . ';', 'endmodule'], s:dir . '/m' . s:i . '.sv')
  execute 'edit' fnameescape(s:dir . '/m' . s:i . '.sv')
endfor
for s:i in range(1, 40)
  call setbufline(bufnr(s:dir . '/m' . s:i . '.sv'), '$', 'endmodule // m')
endfor
let s:srv.rpc_a = function('s:rpc')
wall
let s:srv.rpc_a = s:Rpc
sleep 50m
call TEqual(s:saves, 40, 'each file is asked about')
call TEqual(filter(range(1, 40), 'readfile(s:dir . "/m" . v:val . ".sv")[0] !=# "// saved"'), [], 'and written as the server says')
call TEqual(g:cavim_last_notify, '', 'nothing to say')
call TDone('test_wall')
