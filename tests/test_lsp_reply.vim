" A response that arrives while Vim, waiting for it, runs the callback of
" another message belongs to the one waiting.  Before Vim 9.2.1512 the channel
" callback got it: the request waited its 2 s and came back empty (seen as
" test_nav's selection failing now and then).  The bundle's Vim has the fix;
" an older Vim on the development host cannot pass.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
if !has('patch-9.2.1512')
  call TNote('needs Vim 9.2.1512, this is ' . v:versionlong)
  call TDone('test_lsp_reply SKIPPED')
endif
let s:got = []
function! s:cb(ch, msg) abort
  call add(s:got, has_key(a:msg, 'id') ? 'response' : a:msg.method)
  if !has_key(a:msg, 'id')
    sleep 200m
  endif
endfunction
let s:job = job_start(['python3', expand('<sfile>:p:h') . '/lsp_late_reply.py'],
      \ {'mode': 'lsp', 'callback': function('s:cb')})
let s:reply = ch_evalexpr(s:job, {'method': 'x', 'params': {}}, {'timeout': 10000})
call TEqual(get(s:reply, 'result', 'lost'), 'ok', 'the request gets its response')
call TEqual(s:got, ['note'], 'the callback gets the notification only')
call job_stop(s:job)
call TDone('test_lsp_reply')
