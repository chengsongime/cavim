" gr and rename of names declared in a file that modules `include (in each of them it
" is another signal), of names used in a second header only, of text that means another
" thing in each includer, and of what a class has from its base class.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_include')
let s:all = ['inc/defs.svh', 'inc/state.svh', 'inc/ports.svh', 'inc/count.svh', 'env_pkg.sv',
      \ 'RX.sv', 'TX.sv', 'OTHER.sv', 'TOP.sv']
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
" The index lags a little behind the start and an edit: ask again, but leave it a
" pause, requests go before it.
function! s:gr(file, pat, want) abort
  for l:i in range(20)
    call s:at(a:file, a:pat)
    let l:win = win_getid()
    call setloclist(0, [])
    silent LspShowReferences
    let l:list = sort(map(getloclist(0), '[fnamemodify(bufname(v:val.bufnr), ":t"), v:val.lnum]'))
    call win_gotoid(l:win)
    lclose
    if l:list ==# sort(copy(a:want)) | break | endif
    sleep 300m
  endfor
  return l:list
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

" --- each name: from its declaration and from uses, the same places and no other ------
let s:texts = s:texts()
for [s:old, s:places, s:from] in [
      \ ['LANES', [['state.svh', 1], ['ports.svh', 1], ['ports.svh', 2]],
      \  [['inc/state.svh', '\zsLANES'], ['inc/ports.svh', 'g < \zsLANES']]],
      \ ['WIDTH', [['state.svh', 2], ['state.svh', 3], ['RX.sv', 11], ['TX.sv', 11]],
      \  [['inc/state.svh', 'int \zsWIDTH'], ['RX.sv', '\zsWIDTH'], ['TX.sv', '\zsWIDTH']]],
      \ ['word_t', [['state.svh', 3], ['ports.svh', 1], ['ports.svh', 3], ['TX.sv', 10]],
      \  [['inc/state.svh', '\zsword_t'], ['inc/ports.svh', '\zsword_t'], ['TX.sv', '\zsword_t']]],
      \ ['busy', [['state.svh', 4], ['RX.sv', 10], ['RX.sv', 11], ['TX.sv', 9], ['TX.sv', 12]],
      \  [['inc/state.svh', '\zsbusy'], ['RX.sv', '(\zsbusy'], ['TX.sv', 'assign \zsbusy']]],
      \ ['flip', [['state.svh', 5], ['RX.sv', 10], ['TX.sv', 12]],
      \  [['inc/state.svh', '\zsflip'], ['TX.sv', '\zsflip']]],
      \ ['DEPTH', [['defs.svh', 4], ['RX.sv', 12]],
      \  [['inc/defs.svh', '\zsDEPTH'], ['RX.sv', '\zsDEPTH']]],
      \ ['WIDTH', [['env_pkg.sv', 3], ['OTHER.sv', 1], ['OTHER.sv', 4]],
      \  [['env_pkg.sv', '\zsWIDTH'], ['OTHER.sv', '{\zsWIDTH']]],
      \ ['x', [['TOP.sv', 5], ['TOP.sv', 10]],
      \  [['TOP.sv', '^    struct { int \zsx'], ['TOP.sv', 'level = pend\.\zsx']]],
      \ ['x', [['TOP.sv', 2], ['TOP.sv', 23], ['TOP.sv', 24]],
      \  [['TOP.sv', '^  struct { int \zsx'], ['TOP.sv', 'sum() + pend\.\zsx']]],
      \ ['level', [['TOP.sv', 6], ['TOP.sv', 10], ['TOP.sv', 11]],
      \  [['TOP.sv', '^    int \zslevel'], ['TOP.sv', 'return \zslevel']]],
      \ ['level', [['TOP.sv', 3], ['TOP.sv', 24]],
      \  [['TOP.sv', '^  int \zslevel'], ['TOP.sv', '^    \zslevel  =']]]]
  let s:files = map(copy(s:places), '[matchstr(s:all, "\\%(^\\|/\\)" . v:val[0] . "$"), v:val[1], 1]')
  for [s:file, s:pat] in s:from
    let s:name = s:old . ' from ' . s:file . ' ' . s:pat
    call TEqual(s:gr(s:file, s:pat, s:places), sort(copy(s:places)), 'gr: ' . s:name)
    let s:out = s:rename(s:file, s:pat, 'zz_new')
    call TEqual(s:texts(), s:want(s:texts, s:old, 'zz_new', s:files), 'rename: ' . s:name . ', ' . s:out)
    call s:compiles(s:name)
    " And back, from the same place; the text itself where the old name is one of the
    " module around as well, which would then be hidden: refused.
    if s:old !=# 'level'
      call s:rename(s:file, substitute(s:pat, '\\zs' . s:old, '\\zszz_new', ''), s:old)
    else
      call s:at(s:file, 'zz_new')
      call setline(1, s:texts[index(s:all, s:file)])
      silent wall
    endif
    call TEqual(s:texts(), s:texts, 'back: ' . s:name)
  endfor
endfor

" --- text that is another signal in each includer: refused, with the place -----------
for [s:file, s:pat, s:why] in [
      \ ['RX.sv', 'logic \[1:0\] \zscnt', 'count\.svh:1 is also in .*TX\.sv, which includes this text, and is another one there (.*TX\.sv:7)'],
      \ ['TX.sv', '= \zscnt', 'count\.svh:1 is also in .*RX\.sv, which includes this text, and is another one there (.*RX\.sv:8)'],
      \ ['inc/count.svh', '\zscnt', 'is another one in each file that includes this text (.*RX\.sv:8, .*TX\.sv:7)']]
  let s:out = s:rename(s:file, s:pat, 'zz_new')
  call TMatch(substitute(s:out, '\n', ' ', 'g'), s:why, 'refused: ' . s:file)
  call TEqual(s:texts(), s:texts, 'nothing changed: ' . s:file)
endfor
call TDone('test_rename_include')
