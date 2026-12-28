" gd and gr when the server does not answer: the message does not say that
" there is no definition, and once it answers again they work.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

execute 'cd' fnameescape(TCopyFixture('inactive_nav'))
edit top.sv
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))
let s:pid = job_info(cavim#lsp#server().job).process

call cursor(6, 14)
let g:LspRequestWait = 300
call TSignal('STOP', s:pid)
try
  " kill returns before a busy machine has stopped the process
  let s:stat = '/proc/' . s:pid . '/stat'
  for s:i in range(500)
    if readfile(s:stat)[0] =~# ') T '
      break
    endif
    sleep 10m
  endfor
  call TMatch(readfile(s:stat)[0], ') T ', 'the server is stopped')
  messages clear
  LspGotoDefinition
  let s:gd = execute('messages')
  messages clear
  LspShowReferences
  let s:gr = execute('messages')
finally
  call TSignal('CONT', s:pid)
  unlet g:LspRequestWait
endtry
call TMatch(s:gd, 'no answer from the server, try again', 'gd')
call TTrue(s:gd !~# 'not found', 'not "not found"')
call TMatch(s:gr, 'no answer from the server, try again', 'gr')
call TEqual(line('.'), 6, 'the cursor stays')
messages clear
LspGotoDefinition
call TEqual([line('.'), col('.')], [5, 9], 'gd works when the server answers again: ' . execute('messages'))

call TDone('test_no_answer')
