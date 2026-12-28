" AutoInst: a connection that a macro makes stays as written; an instance it
" cannot fill in is in the menu with the reason.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

function! s:autoinst(inst) abort
  let l:lnum = search('\<' . a:inst . '\>', 'nw')
  let l:reply = cavim#lsp#rpc('textDocument/codeAction', {
        \ 'textDocument': {'uri': cavim#lsp#buffer_uri()},
        \ 'range': {'start': {'line': l:lnum - 1, 'character': 4},
        \           'end': {'line': l:lnum - 1, 'character': 4}},
        \ 'context': {'diagnostics': []}}, {'handleError': 0})
  for l:a in get(l:reply, 'result', []) is v:null ? [] : get(l:reply, 'result', [])
    if get(l:a, 'title', '') =~# '^AutoInst'
      return l:a
    endif
  endfor
  return {}
endfunction

function! s:reason(inst) abort
  return get(get(s:autoinst(a:inst), 'disabled', {}), 'reason', '')
endfunction

execute 'cd' fnameescape(TCopyFixture('autoinst_reasons'))
edit top.sv
call TTrue(TWaitForServer(), 'server ready')
" kid is in the index once the action can run.
for s:i in range(75)
  let s:action = s:autoinst('u_macro')
  if has_key(s:action, 'edit') | break | endif
  sleep 200m
endfor

call TMatch(s:reason('u_position'), 'by position', 'connected by position')
call TMatch(s:reason('u_star'), '`\.\*`', 'connected by .*')
call TMatch(s:reason('u_array'), 'array of instances', 'an array')
call TMatch(s:reason('u_unknown'), 'nowhere is not known', 'a module of no file')

call TTrue(has_key(s:action, 'edit'), 'offered on the instance with a macro')
let s:lnum = search('\<u_macro\>', 'nw')
call TTrue(cavim#codeaction#execute(s:action, s:lnum, s:lnum), 'AutoInst applied')
call cursor(s:lnum, 1)
let s:text = join(getline(s:lnum, search('^ *);', 'n')), "\n")
call TMatch(s:text, '`UNUSED_PIN (busy)', 'the macro stays')
call TTrue(s:text !~# '\.busy', 'its port is not connected twice')
call TMatch(s:text, '\.q *(q)', 'the port that was left out')
if executable('/opt/slang/slang')
  silent write
  let s:out = system('/opt/slang/slang --parse-only top.sv kid.sv 2>&1')
  call TEqual(v:shell_error, 0, 'the result parses: ' . s:out)
endif

call TDone('test_autoinst_reasons')
