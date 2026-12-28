" After the server has died :CvInfo says so, and :CvInfo and the error of a
" command name the way to start it again, which works.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('format')
execute 'edit' fnameescape(s:dir . '/m_bad.sv')
call TTrue(TWaitForServer(), 'server ready')

function! s:info() abort
  CvInfo
  let l:l = filter(getbufline('CavimPreview', 1, '$'), 'v:val =~# "^  server "')
  call cavim#ui#close_preview()
  return get(l:l, 0, '')
endfunction
call TMatch(s:info(), ': attached$', 'running: attached')

call TSignal('KILL', job_info(cavim#lsp#server().job).process)
for s:i in range(100)
  if !get(cavim#lsp#server(), 'running', 0) | break | endif
  sleep 50m
endfor
call TMatch(s:info(), ': stopped (:LspServer restart starts it again)$', 'killed: stopped, and how to start it')
messages clear
Format
call TMatch(execute('messages'), 'server not running, :LspServer restart starts it', ':Format says it too')
silent LspServer restart
call TTrue(TWaitForServer(), 'started again')
call TMatch(s:info(), ': attached$', 'attached again')
let s:tick = b:changedtick
Format
call TTrue(b:changedtick > s:tick, ':Format works again')
call TDone('test_server_stopped')
