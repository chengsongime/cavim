" A Vim that is killed (or crashes, or loses its terminal) must not leave its
" server behind: 382 of them had piled up on the development machine, 8 GB.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = TCopyFixture('trace')
let s:file = get(glob(s:dir . '/**/*.sv', 0, 1), 0, '')
let s:out = s:dir . '/server.pid'
call writefile(['execute "edit" ' . string(s:file),
      \ 'for i in range(200) | if get(cavim#lsp#server(), "ready", 0) | break | endif | sleep 50m | endfor',
      \ 'call writefile([job_info(cavim#lsp#server().job).process], ' . string(s:out . '.tmp') . ')',
      \ 'call rename(' . string(s:out . '.tmp') . ', ' . string(s:out) . ')',
      \ 'sleep 120'], s:dir . '/child.vim')
let s:job = job_start([v:progpath, '-Nu', expand('<sfile>:p:h') . '/minimal.vim', '-S', s:dir . '/child.vim'],
      \ {'in_io': 'null', 'out_io': 'null', 'err_io': 'null'})
for s:i in range(300)
  if filereadable(s:out) | break | endif
  sleep 50m
endfor
let s:pid = str2nr(get(filereadable(s:out) ? readfile(s:out) : [], 0, '0'))
call TTrue(s:pid > 0, 'the child Vim started a server')
call TTrue(isdirectory('/proc/' . s:pid), 'and it runs')
call job_stop(s:job, 'kill')
for s:i in range(300)
  if !isdirectory('/proc/' . s:pid) | break | endif
  sleep 50m
endfor
call TFalse(isdirectory('/proc/' . s:pid), 'the server ends after its Vim was killed')
call TDone('test_server_exit')
