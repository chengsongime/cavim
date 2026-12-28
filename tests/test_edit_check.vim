" Before a command writes RTL the server parses what is about to be written:
" an edit that would add a syntax error is not applied without a word.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_two')
let s:top = s:d . '/top.sv'
let s:m1 = s:d . '/m1.sv'
let s:disk = [readfile(s:top), readfile(s:m1)]
execute 'edit' fnameescape(s:top)
call TTrue(TWaitForServer(), 'server ready')
call TTrue(cavim#lsp#has_command('checkEdit'), 'the server checks edits')

function! s:insert(line, col, text) abort
  let l:at = {'line': a:line, 'character': a:col}
  return {'range': {'start': l:at, 'end': l:at}, 'newText': a:text}
endfunction
function! s:apply(changes, answers) abort
  let g:cavim_last_confirm = ''
  call cavim#config_set({'test_confirms': a:answers})
  let l:edit = {}
  for [l:file, l:edits] in items(a:changes)
    let l:edit[cavim#lsp#uri_from_fname(l:file)] = l:edits
  endfor
  return cavim#lsp#apply_workspace_edit({'changes': l:edit})
endfunction

" 1. A good edit asks nothing, also with a file that is not open.
let s:good = {s:top : [s:insert(4, 0, "  logic n;\n")], s:m1 : [s:insert(0, 0, "// one\n")]}
call TEqual(s:apply(s:good, []), 2, 'good edit applied')
call TEqual(g:cavim_last_confirm, '', 'no question')
silent undo
call TEqual(getline(1, '$'), s:disk[0], 'undone')
execute 'buffer' bufnr(s:m1)
silent undo
execute 'buffer' bufnr(s:top)

" 2. A connection without its comma: said with the line as it would be, and
" with Cancel no file of the edit is touched.
let s:bad = {s:top : [s:insert(4, 0, "  logic n;\n"), s:insert(6, 13, " .x(n)")], s:m1 : [s:insert(0, 0, "// one\n")]}
call TEqual(s:apply(s:bad, [0]), -1, 'cancelled')
call TMatch(g:cavim_last_confirm, 'would add a syntax error', 'says what is wrong')
call TMatch(g:cavim_last_confirm, 'top\.sv:8: .*\n    \.one_d(d) \.x(n)', 'file, line and text')
call TEqual(g:cavim_last_apply.aborted, 'syntax', 'aborted')
call TEqual(getline(1, '$'), s:disk[0], 'buffer as before')
call TEqual([readfile(s:top), readfile(s:m1)], s:disk, 'disk as before')

" 3. The user may want it all the same.
call TEqual(s:apply(s:bad, [1]), 2, 'applied when the user says so')
call TMatch(getline(8), '\.x(n)', 'the edit is there')

" 4. Now the error is the file's own: other edits are not held up by it.
call TEqual(s:apply({s:top : [s:insert(0, 0, "// two\n")]}, []), 1, 'an old error does not count')
call TEqual(g:cavim_last_confirm, '', 'no question')

" 5. A save asks nothing: it is written without the edit.  The server makes no
" such edit, so its answer is given here.
silent! %bwipeout!
let s:d = TCopyFixture('autoarg_save')
let s:disk = readfile(s:d . '/legacy_alu.v')
execute 'edit' fnameescape(s:d . '/legacy_alu.v')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))
let s:asked = []
function! cavim#lsp#edit_errors(groups, ...) abort
  call extend(s:asked, a:groups)
  return [{'uri': a:groups[0][0], 'line': 2, 'message': "expected ')'", 'text': 'x'}]
endfunction
let g:cavim_last_notify = ''
silent write
call TEqual(map(copy(s:asked), 'v:val[0]'), [cavim#lsp#buffer_uri()], 'the edit on save is checked')
call TEqual(readfile(s:d . '/legacy_alu.v'), s:disk, 'saved as it was')
for s:i in range(100)
  if !empty(g:cavim_last_notify) | break | endif
  sleep 20m
endfor
call TMatch(g:cavim_last_notify, "Saved as it is: .*(line 2: expected ')')", 'and says so')
call TDone('test_edit_check')
