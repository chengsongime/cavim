" gd, gr, K and completion on the field of a struct behind any number of
" selects, next to a signal and to a type of another module of the same name.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_selects')
execute 'edit' fnameescape(s:dir . '/A.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))

function! s:at(file, pat) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  call cavim#lsp#wait_parsed(bufnr('%'))
  call cursor(1, 1)
  call TTrue(search(a:pat, 'cW') > 0, a:file . ': ' . a:pat)
endfunction
" The index can lag behind the start: ask until the answer is there.
" :only: after :silent the client opens a window for each jump.
function! s:gd(file, pat) abort
  for l:i in range(100)
    only
    call s:at(a:file, a:pat)
    let l:from = [bufnr('%')] + getcurpos()[1:2]
    silent LspGotoDefinition
    let l:to = [bufnr('%')] + getcurpos()[1:2]
    if l:to != l:from | return [expand('%:t'), line('.'), col('.'), expand('<cword>')] | endif
    sleep 50m
  endfor
  return []
endfunction
function! s:gr(file, pat, want) abort
  for l:i in range(100)
    only
    call s:at(a:file, a:pat)
    let l:win = win_getid()
    call setloclist(0, [])
    silent LspShowReferences
    let l:list = sort(map(getloclist(0), '[fnamemodify(bufname(v:val.bufnr), ":t"), v:val.lnum]'))
    call win_gotoid(l:win)
    lclose
    if l:list ==# sort(copy(a:want)) | break | endif
    sleep 50m
  endfor
  return l:list
endfunction
function! s:hover(file, pat) abort
  call s:at(a:file, a:pat)
  return json_encode(cavim#lsp#rpc('textDocument/hover', {'textDocument': {'uri': cavim#lsp#buffer_uri()},
        \ 'position': {'line': line('.') - 1, 'character': col('.') - 1}}))
endfunction
function! s:offered(line) abort
  call s:at('A.sv', '^    assign q')
  call append(line('.') - 1, a:line)
  call cursor(line('.') - 1, 1)
  call cavim#lsp#wait_parsed(bufnr('%'))
  let l:reply = cavim#lsp#rpc('textDocument/completion', {'textDocument': {'uri': cavim#lsp#buffer_uri()},
        \ 'position': {'line': line('.') - 1, 'character': strlen(a:line)}})
  edit!
  return sort(map(copy(l:reply.result.items), 'v:val.label'))
endfunction

let s:field = ['types_pkg.sv', 2, 44, 'mm']
for s:pat in ['p2\[0\]\[1\]\.\zsmm = ', 'mix\[2\]\[i.*\.\zsmm', 'u3\[1\]\[0\]\[1\]\.\zsmm = ', 'o1\[0\]\.sub\.\zsmm = ',
      \ 'o1\[1\]\.ar\[p2.*\]\.\zsmm', 'o1\[1\]\.ar\[p2\[0\]\[1\]\.\zsmm', '^            \.\zsmm', 'pin\[i\]\[1\]\.\zsmm']
  call TEqual(s:gd('A.sv', s:pat), s:field, 'gd: ' . s:pat)
endfor
call TEqual(s:gd('A.sv', 'o1\[1\]\.\zsar\['), ['types_pkg.sv', 3, 50, 'ar'], 'gd: the member before the last select')
call TEqual(s:gd('A.sv', 'mm = \zsmm;'), ['A.sv', 7, 21, 'mm'], 'gd: the signal')
call TEqual(s:gd('B.sv', 'q = x\[0\]\[1\]\.\zsmm'), ['B.sv', 6, 44, 'mm'], 'gd: the type of the module itself')
let s:want = [['types_pkg.sv', 2], ['C.sv', 8]] + map([20, 21, 22, 23, 24, 24, 26, 28, 28, 28, 28, 29, 29, 29], '["A.sv", v:val]')
call TEqual(s:gr('A.sv', 'o1\[0\]\.sub\.\zsmm = ', s:want), sort(copy(s:want)), 'gr: the field')
call TEqual(s:gr('A.sv', 'mm = \zsmm;', [['A.sv', 7], ['A.sv', 13], ['A.sv', 20]]), [['A.sv', 13], ['A.sv', 20], ['A.sv', 7]], 'gr: the signal')
call TMatch(s:hover('A.sv', 'o1\[1\]\.ar\[p2.*\]\.\zsmm'), 'mm', 'K: the field')
call TEqual(s:offered('    assign z = p2[0][1].'), ['mm', 'v'], 'completion: two selects')
call TEqual(s:offered('    assign z = u3[1][i][0].'), ['mm', 'v'], 'completion: three selects')
call TEqual(s:offered('    assign z = o1[1].'), ['ar', 'sub'], 'completion: one level')
call TEqual(s:offered('    assign z = o1[1].ar[0].'), ['mm', 'v'], 'completion: a level deeper')
call TEqual(s:offered('    assign z = rows[1][2].'), ['mm', 'v'], 'completion: a dimension of the typedef')
call TDone('test_select_nav')
