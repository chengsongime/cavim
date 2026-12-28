" :LspRename waits for a busy server, says why nothing was renamed, and tells
" what it did only once the edit is made.  It gave up silently after 2 seconds,
" and the server's notice appeared all the same.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_wildcard')
function! s:rename(to, stop) abort
  messages clear
  let l:pid = job_info(cavim#lsp#server().job).process
  if a:stop > 0
    call TSignal('STOP', l:pid)
    call job_start(['sh', '-c', 'sleep ' . string(a:stop) . '; kill -CONT ' . l:pid])
  endif
  let l:start = reltime()
  execute 'LspRename' a:to
  let s:took = reltimefloat(reltime(l:start))
  return execute('messages')
endfunction
execute 'edit' fnameescape(s:dir . '/top.sv')
let s:top = bufnr('%')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'), 5000)

" The project is indexed first, however soon the question comes.
call cursor(1, 1) | call search('logic \zsbusy')
let s:out = s:rename('stall', 2.6)
call TTrue(s:took > 2.4, 'waited longer than 2 seconds: ' . string(s:took))
call TMatch(join(getline(1, '$'), "\n"), 'logic stall', 'renamed')
call TMatch(s:out, 'Rename: 2 `\.\*` got an explicit connection', 'and said so')

" Refused by the server: the reason, and nothing about a rename done.
let s:before = getline(1, '$')
let s:out = s:rename('hold', 0)
call TMatch(s:out, '`hold` is already used in module `TOP`', 'the reason')
call TFalse(s:out =~# 'textDocument\|RequestFailed', 'in words, without the protocol around it')
call TFalse(s:out =~# 'explicit connection\|applied', 'nothing was done')
call TEqual(getline(1, '$'), s:before, 'nothing changed')

" Right after an edit: the text as it is now, not "no name at the cursor".
for s:i in range(5)
  call append(line('$') - 1, repeat(['  // ' . s:i], 200))
  let s:out = s:rename('stall' . s:i, 0)
  call TMatch(getline('.'), 'logic stall' . s:i . '\>', 'right after an edit, ' . s:i . ': ' . s:out[-200:])
endfor

" The edit cannot be made: no notice either.
execute 'edit' fnameescape(s:dir . '/leaf.sv')
setlocal nomodifiable
execute 'edit' fnameescape(s:dir . '/top.sv')
call cursor(1, 1) | call search('U_LEAF')
execute 'edit' fnameescape(s:dir . '/leaf.sv')
call cursor(1, 1) | call search('\<busy\>')
execute 'buffer' s:top
call cursor(1, 1) | call search('\<LEAF\>')
let s:before = getline(1, '$')
let s:out = s:rename('LEAF2', 0)
call TMatch(s:out, 'Edit not applied, no file was changed', 'leaf.sv cannot be changed')
call TEqual(getline(1, '$'), s:before, 'so top.sv is not either')
call setbufvar(bufnr(s:dir . '/leaf.sv'), '&modifiable', 1)

" Without a name it is asked for.
call cavim#config_set({'test_inputs': ['LEAF3']})
call s:rename('', 0)
call TEqual(g:cavim_last_input.default, 'LEAF', 'the old name to start from')
call TMatch(join(getline(1, '$'), "\n"), '\<LEAF3\>', 'renamed to the answer')

" The server ends while it works on it: said at once.
let s:job = cavim#lsp#server().job
let s:pid = job_info(s:job).process
call TSignal('STOP', s:pid)
call job_start(['sh', '-c', 'sleep 0.5; kill -KILL ' . s:pid])
messages clear
let s:start = reltime()
LspRename LEAF4
call TTrue(reltimefloat(reltime(s:start)) < 15, 'does not wait for a server that is gone')
call TMatch(execute('messages'), 'nothing was changed.*server exited', 'and says so')
call TDone('test_rename_wait')
