" :Format gets the changed lines instead of LSP edits; they are parsed before they
" are written like any other edit.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_two')
execute 'edit' fnameescape(s:d . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))
let s:text = getline(1, '$')
let s:n = len(s:text)

function! s:hunk(first, count, lines) abort
  return {'first': a:first, 'count': a:count, 'lines': len(a:lines), 'text': join(a:lines, "\n")}
endfunction
function! s:apply(hunks, answers) abort
  let g:cavim_last_confirm = ''
  call cavim#config_set({'test_confirms': a:answers})
  return cavim#lsp#apply_lines(bufnr('%'), a:hunks, line('$'))
endfunction

" 1. Lines that would not parse: asked, and with Cancel nothing changes.
let s:bad = [s:hunk(0, 1, ['', s:text[0]]), s:hunk(s:n - 1, 1, [])]
call TEqual(s:apply(s:bad, [0]), -1, 'refused')
call TMatch(g:cavim_last_confirm, 'would add a syntax error', 'says what is wrong')
call TEqual(g:cavim_last_apply.aborted, 'syntax', 'aborted')
call TEqual(getline(1, '$'), s:text, 'the text as before')

" 2. Good ones ask nothing: at the start, taken away, behind the last line.
let s:good = [s:hunk(0, 1, ['', s:text[0]]), s:hunk(s:n, 0, ['// end'])]
call TEqual(s:apply(s:good, []), 1, 'applied')
call TEqual(g:cavim_last_confirm, '', 'no question')
call TEqual(getline(1, '$'), [''] + s:text + ['// end'], 'the lines are there')
call TEqual(s:apply([s:hunk(0, 1, []), s:hunk(s:n + 1, 1, [])], []), 1, 'taken away')
call TEqual(g:cavim_last_confirm, '', 'no question')
call TEqual(getline(1, '$'), s:text, 'as at first')
setlocal noeol nofixeol
call TEqual(s:apply([s:hunk(s:n, 0, ['// end'])], []), 1, 'behind a last line without its end')
call TEqual(g:cavim_last_confirm, '', 'no question')
undo

" 3. :Format itself is checked.
let s:asked = []
function! cavim#lsp#edit_errors(groups, ...) abort
  call extend(s:asked, a:groups)
  return [{'uri': a:groups[0][0], 'line': 2, 'message': "expected ')'", 'text': 'x'}]
endfunction
call setline(2, '        ' . getline(2))
let s:text = getline(1, '$')
call cavim#config_set({'test_confirms': [0]})
Format
call TEqual(map(copy(s:asked), 'v:val[0]'), [cavim#lsp#buffer_uri()], 'its lines are checked')
call TEqual(getline(1, '$'), s:text, 'and not written')
call TDone('test_format_check')
