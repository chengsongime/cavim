" gd, gr, K and rename of a member of a struct or union written without a typedef,
" next to a signal and to a nested struct's member of the same name.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_unnamed')
let s:all = ['cfg_pkg.sv', 'QUEUE.sv', 'TOP.sv']
function! s:texts() abort
  return map(copy(s:all), 'readfile(s:dir . "/" . v:val)')
endfunction
function! s:at(file, pat) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  call TTrue(TWaitForServer(), 'server ready ' . a:file)
  call cavim#lsp#wait_parsed(bufnr('%'))
  call cursor(1, 1)
  call TTrue(search(a:pat, 'cW') > 0, a:file . ': ' . a:pat)
endfunction
" The index can lag behind the start: ask until the answer is there.
function! s:gd(file, pat, want) abort
  let l:to = []
  for l:i in range(100)
    call s:at(a:file, a:pat)
    call execute('LspGotoDefinition') " with :silent, a modifier, it opens a window
    let l:to = [expand('%:t'), line('.'), col('.')]
    if l:to == a:want | break | endif
    sleep 50m
  endfor
  return l:to
endfunction
function! s:gr(file, pat, want) abort
  for l:i in range(100)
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
" Rename the name at the end of the pattern; no question may come.
function! s:rename(file, pat, to) abort
  call s:at(a:file, a:pat)
  messages clear
  let g:cavim_last_confirm = ''
  let g:cavim.test_confirms = []
  let l:out = execute('LspRename ' . a:to) . execute('messages')
  call TEqual(g:cavim_last_confirm, '', a:to . ': nothing to ask, ' . l:out)
  silent wall
  return l:out
endfunction
" The texts with the old name replaced at [file, line, nth match in it].
function! s:want(texts, old, new, places) abort
  let l:want = deepcopy(a:texts)
  for [l:file, l:line, l:nth] in a:places
    let l:lines = l:want[index(s:all, l:file)]
    let l:at = match(l:lines[l:line - 1], '\<' . a:old . '\>', 0, l:nth)
    call TTrue(l:at >= 0, 'place ' . l:file . ':' . l:line)
    let l:text = l:lines[l:line - 1]
    let l:lines[l:line - 1] = strpart(l:text, 0, l:at) . a:new . strpart(l:text, l:at + strlen(a:old))
  endfor
  return l:want
endfunction
if !executable('/opt/slang/slang')
  call TNote('compile checks SKIPPED (no slang)')
endif
function! s:compiles(what) abort
  if executable('/opt/slang/slang')
    let l:out = system('cd ' . shellescape(s:dir) . ' && /opt/slang/slang -f design.f --top TOP 2>&1')
    call TEqual(v:shell_error, 0, a:what . ' compiles: ' . l:out)
  endif
endfunction
call s:compiles('the fixture')

" --- definition and references, from the declaration and from uses ------------------
let s:decl = ['QUEUE.sv', 8, 41]
let s:uses = map([8, 21, 22, 23, 23, 25], '["QUEUE.sv", v:val]')->sort()
for s:pat in ['logic  *\zswaiting;', 'pend\[0\]\.\zswaiting <=', '''{\zswaiting: d', 'one\.\zswaiting ', '{one\.\zswaiting,']
  call TEqual(s:gd('QUEUE.sv', s:pat, s:decl), s:decl, 'gd: ' . s:pat)
  call TEqual(s:gr('QUEUE.sv', s:pat, s:uses), s:uses, 'gr: ' . s:pat)
endfor
call TEqual(s:gd('QUEUE.sv', 'sub\.\zswaiting', ['QUEUE.sv', 9, 31]), ['QUEUE.sv', 9, 31], 'gd: nested')
call TEqual(s:gd('QUEUE.sv', 'half\.\zshi', ['QUEUE.sv', 14, 31]), ['QUEUE.sv', 14, 31], 'gd: in a union')
call TEqual(s:gd('QUEUE.sv', 'pend\[0\]\.waiting <= \zswaiting', ['QUEUE.sv', 16, 11]), ['QUEUE.sv', 16, 11], 'gd: the signal')
call TEqual(s:gd('TOP.sv', 'CFG\.\zson', ['cfg_pkg.sv', 3, 21]), ['cfg_pkg.sv', 3, 21], 'gd: of a package, imported')
call TEqual(s:gd('QUEUE.sv', 'CFG\.\zson', ['cfg_pkg.sv', 3, 21]), ['cfg_pkg.sv', 3, 21], 'gd: of a package, qualified')
let s:shown = s:hover('QUEUE.sv', 'one\.\zswaiting ')
call TMatch(s:shown, '\*\*waiting\*\* — \*field\*.*logic', 'K: the member')
call TTrue(stridx(s:shown, 'struct$') < 0, 'K: no name that is not in the source: ' . s:shown)

" --- rename: the member, the nested one, the signal, the one of the package ---------
let s:texts = s:texts()
for [s:file, s:pat, s:old, s:new, s:places] in [
      \ ['QUEUE.sv', 'pend\[0\]\.\zswaiting &', 'waiting', 'queued',
      \  [['QUEUE.sv', 8, 1], ['QUEUE.sv', 21, 1], ['QUEUE.sv', 22, 1], ['QUEUE.sv', 23, 1], ['QUEUE.sv', 23, 1], ['QUEUE.sv', 25, 1]]],
      \ ['QUEUE.sv', '{ logic \zswaiting', 'waiting', 'inner', [['QUEUE.sv', 9, 1], ['QUEUE.sv', 22, 1], ['QUEUE.sv', 23, 1]]],
      \ ['QUEUE.sv', '^    logic \zswaiting', 'waiting', 'sig',
      \  [['QUEUE.sv', 16, 1], ['QUEUE.sv', 18, 1], ['QUEUE.sv', 21, 1], ['QUEUE.sv', 22, 1], ['QUEUE.sv', 25, 1]]],
      \ ['QUEUE.sv', 'half\.\zshi', 'hi', 'top_half', [['QUEUE.sv', 14, 1], ['QUEUE.sv', 25, 1]]],
      \ ['TOP.sv', 'CFG\.\zson', 'on', 'enabled', [['cfg_pkg.sv', 3, 1], ['cfg_pkg.sv', 5, 1], ['QUEUE.sv', 18, 1], ['TOP.sv', 8, 1]]]]
  let s:texts = s:want(s:texts, s:old, s:new, s:places)
  let s:out = s:rename(s:file, s:pat, s:new)
  call TEqual(s:texts(), s:texts, 'rename to ' . s:new . ', ' . s:out)
  call s:compiles(s:new)
endfor
call TDone('test_rename_unnamed')
