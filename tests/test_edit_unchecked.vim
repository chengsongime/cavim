" The syntax check before an edit is written can fail or time out, and an old
" server has none: that is not "no errors".  The user is asked, and a save, which
" asks nothing, leaves the edit out.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_two')
let s:top = s:d . '/top.sv'
let s:m1 = s:d . '/m1.sv'
let s:disk = [readfile(s:top), readfile(s:m1)]
execute 'edit' fnameescape(s:d . '/m2.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))

function! s:apply(answers) abort
  let l:edit = {}
  for l:file in [s:top, s:m1]
    let l:edit[cavim#lsp#uri_from_fname(l:file)] = [{'range': {'start': {'line': 0, 'character': 0},
          \ 'end': {'line': 0, 'character': 0}}, 'newText': "// new\n"}]
  endfor
  let g:cavim_last_confirm = ''
  call cavim#config_set({'test_confirms': a:answers})
  return cavim#lsp#apply_workspace_edit({'changes': l:edit})
endfunction
function! s:refused(why, label) abort
  call TEqual(s:apply([0]), -1, a:label . ': cancelled')
  call TMatch(g:cavim_last_confirm, '^This edit was not checked for syntax errors (.*' . a:why, a:label . ': says why')
  call TEqual(g:cavim_last_apply.aborted, 'unchecked', a:label . ': reported')
  call TEqual([readfile(s:top), readfile(s:m1)], s:disk, a:label . ': disk as before')
  call TEqual(filter([s:top, s:m1], 'bufloaded(v:val)'), [], a:label . ': no buffer made')
  let g:cavim_last_confirm = ''
  let l:text = getline(1, '$')
  call cavim#config_set({'test_confirms': [0]})
  call TEqual(cavim#lsp#apply_lines(bufnr('%'), [{'first': 0, 'count': 0, 'lines': 1, 'text': '// new'}], line('$')),
        \ -1, a:label . ': the lines of :Format too')
  call TMatch(g:cavim_last_confirm, a:why, a:label . ': says why')
  call TEqual(getline(1, '$'), l:text, a:label . ': the text as before')
endfunction

" 1. The answer to the check, as it can come.  All other requests are the server's.
let s:srv = cavim#lsp#functions()
let s:Rpc = s:srv.rpc_a
let s:answer = 'throw'
function! s:rpc(method, params, callback) abort
  if get(a:params, 'command', '') !=# 'lazyverilog.checkEdit' || s:answer ==# 'real'
    return s:Rpc(a:method, a:params, a:callback)
  elseif s:answer ==# 'throw'
    throw 'E631: write failed'
  endif
  call timer_start(1, {-> call(a:callback, [{}] + s:reply)})
  return 4711
endfunction
let s:srv.rpc_a = function('s:rpc')
call s:refused('write failed', 'not sent')
let s:answer = 'give'
let s:reply = [v:null, {'code': -32603, 'message': 'internal error'}]
call s:refused('internal error', 'error')
let s:reply = [v:null, {}]
call s:refused('no answer', 'empty answer')
let s:reply = [{'files': 0, 'errors': []}, {}]
call s:refused('only 0 of', 'files it could not read')

" 2. The user may want it all the same.
call TEqual(s:apply([1]), 2, 'applied when the user says so')
call TEqual([readfile(s:top)[0], readfile(s:m1)[0]], ['// new', '// new'], 'and written')

" 3. Checked: no question.
let s:answer = 'real'
call TEqual(s:apply([]), 2, 'a checked edit is applied')
call TEqual(g:cavim_last_confirm, '', 'no question')

" 4. A server without the command, and none at all.
%bwipeout!
execute 'edit' fnameescape(s:d . '/m2.sv')
call writefile(s:disk[0], s:top)
call writefile(s:disk[1], s:m1)
call TTrue(TWaitForServer(), 'server ready')
let s:list = cavim#lsp#server().caps.executeCommandProvider
let s:list.commands = filter(copy(s:list.commands), 'v:val !~# "checkEdit"')
call s:refused('cannot check edits', 'old server')

" 5. A save: written without the edit, and says so.
silent! %bwipeout!
let s:d = TCopyFixture('autoarg_save')
let s:disk = readfile(s:d . '/legacy_alu.v')
execute 'edit' fnameescape(s:d . '/legacy_alu.v')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))
let s:list = cavim#lsp#server().caps.executeCommandProvider
let s:list.commands = filter(copy(s:list.commands), 'v:val !~# "checkEdit"')
let g:cavim_last_notify = ''
silent write
call TEqual(readfile(s:d . '/legacy_alu.v'), s:disk, 'saved as it was')
for s:i in range(100)
  if !empty(g:cavim_last_notify) | break | endif
  sleep 20m
endfor
call TMatch(g:cavim_last_notify, '^Saved as it is: .*could not be checked (this language server', 'and says so')
call TDone('test_edit_unchecked')
