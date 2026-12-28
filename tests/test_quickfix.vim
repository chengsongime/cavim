" Quick fixes: a background-compilation diagnostic (width-trunc) offers a
" server fix through :CvAction, which our picker applies.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('quickfix')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
let s:lnum = search('assign o_a', 'n')

" Background compilation starts 1.5 s after the last edit; wait for the
" truncation warning to be published.
function! s:trunc_diag() abort
  for l:d in lsp#diag#GetDiagsForBuf(bufnr('%'))
    if get(l:d, 'message', '') =~? 'trunc\|width'
      return l:d
    endif
  endfor
  return {}
endfunction
let s:waited = 0
while empty(s:trunc_diag()) && s:waited < 15000
  sleep 200m
  let s:waited += 200
endwhile
let s:diag = s:trunc_diag()
call TTrue(!empty(s:diag), 'width truncation diagnostic published')
call TNote('diag: ' . string(s:diag))
call TEqual(get(get(get(s:diag, 'range', {}), 'start', {}), 'line', -1), s:lnum - 1,
      \ 'diagnostic on the assign line')

" The picker must offer the fix; choose it by title.
let s:uri = cavim#lsp#buffer_uri()
let s:reply = cavim#lsp#rpc('textDocument/codeAction', {
      \ 'textDocument': {'uri': s:uri},
      \ 'range': {'start': {'line': s:lnum - 1, 'character': 0},
      \           'end': {'line': s:lnum - 1, 'character': 0}},
      \ 'context': {'diagnostics': [s:diag]}}, {'handleError': 0})
let s:titles = map(copy(get(s:reply, 'result', [])), 'v:val.title')
call TNote('actions: ' . string(s:titles))
let s:idx = index(s:titles, 'Cast to 8 bits')
call TTrue(s:idx >= 0, 'server offers "Cast to 8 bits" for the published diagnostic')

" Now the real user path: :CvAction collects diagnostics itself.
call cursor(s:lnum, 1)
let g:cavim.test_selects = [s:idx]
CvAction
call TMatch(getline(s:lnum), "assign o_a = 8'(i_b);", 'fix applied by the picker')

" After the fix the warning goes away.
let s:waited = 0
while !empty(s:trunc_diag()) && s:waited < 15000
  sleep 200m
  let s:waited += 200
endwhile
call TTrue(empty(s:trunc_diag()), 'warning cleared after fix')

call TDone('test_quickfix')
