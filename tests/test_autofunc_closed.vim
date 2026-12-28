" AutoFunc on a function of a package whose file is not open.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" The AutoFunc action on word a:word.
function! s:autofunc(word) abort
  call cursor(1, 1)
  let [l:lnum, l:col] = searchpos('\<' . a:word . '\>')
  let l:at = {'line': l:lnum - 1, 'character': l:col - 1}
  let l:reply = cavim#lsp#rpc('textDocument/codeAction', {
        \ 'textDocument': {'uri': cavim#lsp#buffer_uri()},
        \ 'range': {'start': l:at, 'end': l:at},
        \ 'context': {'diagnostics': []}}, {'handleError': 0})
  for l:a in get(l:reply, 'result', []) is v:null ? [] : get(l:reply, 'result', [])
    if get(l:a, 'title', '') =~# '^AutoFunc'
      return l:a
    endif
  endfor
  return {}
endfunction

execute 'cd' fnameescape(TCopyFixture('autofunc_closed'))
edit top.sv
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(75)
  let s:action = s:autofunc('to_full')
  if has_key(s:action, 'edit') | break | endif
  sleep 200m
endfor
call TEqual(bufnr('types_pkg.sv'), -1, 'the package is not open')
call TMatch(get(get(s:autofunc('levels'), 'disabled', {}), 'reason', ''), 'levels has no arguments', 'the reason')
call TTrue(has_key(s:action, 'edit'), 'AutoFunc offered')
call TTrue(cavim#codeaction#execute(s:action, 6, 6), 'AutoFunc applied')
let s:text = substitute(join(getline(1, '$'), ''), ' ', '', 'g')
call TMatch(s:text, 'assignfull=to_full(\.pc(pc),\.low(2''b00));', 'the arguments by name')

call TDone('test_autofunc_closed')
