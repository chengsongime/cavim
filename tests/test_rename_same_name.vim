" gd, gr and rename where two things share a spelling: an enum constant of two packages, a
" type and a member, a function of a package and of a module, a package, an interface, a
" module or a class and what is declared with it, a loop variable and the module's.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_same_name')
let s:all = filter(readfile(s:dir . '/design.f'), 'v:val !=# ""')
function! s:texts() abort
  return map(copy(s:all), 'readfile(s:dir . "/" . v:val)')
endfunction
let s:texts = s:texts()
" Byte column, from 0, of the n-th word s:old in a line of the fixture.
function! s:col(place, old) abort
  let l:at = match(s:texts[index(s:all, a:place[0])][a:place[1] - 1], '\<' . a:old . '\>', 0, a:place[2])
  call TTrue(l:at >= 0, 'place ' . string(a:place) . ' ' . a:old)
  return l:at
endfunction
function! s:at(place, old) abort
  silent only
  execute 'edit' fnameescape(s:dir . '/' . a:place[0])
  call TTrue(TWaitForServer(), 'server ready ' . a:place[0])
  call cavim#lsp#wait_parsed(bufnr('%'))
  call cursor(a:place[1], s:col(a:place, a:old) + 1)
endfunction
" The index lags a little behind the start and an edit: ask again, but leave it a
" pause, requests go before it.
function! s:gr(place, old, want) abort
  for l:i in range(20)
    call s:at(a:place, a:old)
    let l:win = win_getid()
    call setloclist(0, [])
    silent LspShowReferences
    let l:list = sort(map(getloclist(0), '[fnamemodify(bufname(v:val.bufnr), ":t"), v:val.lnum, v:val.col]'))
    call win_gotoid(l:win)
    lclose
    if l:list ==# a:want | break | endif
    sleep 300m
  endfor
  return l:list
endfunction
function! s:rename(place, old, to) abort
  call s:at(a:place, a:old)
  messages clear
  let g:cavim_last_confirm = ''
  let g:cavim.test_confirms = []
  let l:out = execute('LspRename ' . a:to) . execute('messages')
  call TEqual(g:cavim_last_confirm, '', a:old . ': nothing to ask, ' . l:out)
  silent wall
  return l:out
endfunction
function! s:want(old, new, places) abort
  let l:want = deepcopy(s:texts)
  " The last one of a line first, the others keep their columns.
  for l:place in reverse(sort(copy(a:places)))
    let l:lines = l:want[index(s:all, l:place[0])]
    let l:text = l:lines[l:place[1] - 1]
    let l:at = s:col(l:place, a:old)
    let l:lines[l:place[1] - 1] = strpart(l:text, 0, l:at) . a:new . strpart(l:text, l:at + strlen(a:old))
  endfor
  return l:want
endfunction
function! s:restore() abort
  for l:file in s:all
    if bufnr(s:dir . '/' . l:file) > 0
      call setbufline(bufnr(s:dir . '/' . l:file), 1, s:texts[index(s:all, l:file)])
    else
      call writefile(s:texts[index(s:all, l:file)], s:dir . '/' . l:file)
    endif
  endfor
  silent wall
endfunction
if !executable('/opt/slang/slang')
  call TNote('compile checks SKIPPED (no slang)')
endif
function! s:compiles(what, top) abort
  if executable('/opt/slang/slang')
    let l:out = system('cd ' . shellescape(s:dir) . ' && /opt/slang/slang -f design.f --top ' . a:top . ' 2>&1')
    call TEqual(v:shell_error, 0, a:what . ' compiles: ' . l:out)
  endif
endfunction
call s:compiles('the fixture', 'TOP')

" --- each thing: every place of it leads to the first one, and to these places only --
for [s:old, s:places] in [
      \ ['IDLE', [['bus_pkg.sv', 2, 1], ['LINK_RX.sv', 4, 1], ['LINK_RX.sv', 4, 2], ['LINK_TX.sv', 12, 1]]],
      \ ['IDLE', [['dma_pkg.sv', 2, 1], ['LINK_TX.sv', 9, 1], ['LINK_TX.sv', 9, 2]]],
      \ ['tag', [['bus_pkg.sv', 3, 1], ['LINK_TX.sv', 4, 1], ['LINK_TX.sv', 12, 1]]],
      \ ['tag', [['bus_pkg.sv', 4, 1], ['LINK_TX.sv', 10, 2], ['LINK_TX.sv', 11, 1]]],
      \ ['tag', [['LINK_TX.sv', 3, 1], ['LINK_TX.sv', 10, 1], ['LINK_TX.sv', 11, 2]]],
      \ ['next', [['bus_pkg.sv', 5, 1], ['LINK_RX.sv', 10, 1], ['LINK_TX.sv', 7, 1]]],
      \ ['next', [['LINK_TX.sv', 6, 1], ['LINK_TX.sv', 10, 1]]],
      \ ['cfg', [['dma_pkg.sv', 4, 1], ['LINK_TX.sv', 1, 1]]],
      \ ['cfg', [['TOP.sv', 2, 1], ['TOP.sv', 4, 1], ['TOP.sv', 5, 1], ['TOP.sv', 6, 1]]],
      \ ['agent', [['env_pkg.sv', 2, 1], ['env_pkg.sv', 6, 1]]],
      \ ['agent', [['env_pkg.sv', 7, 1], ['env_pkg.sv', 9, 1], ['env_pkg.sv', 10, 1]]],
      \ ['link', [['link.sv', 1, 1], ['LINK_RX.sv', 1, 1], ['LINK_TX.sv', 1, 1], ['TOP.sv', 3, 1]]],
      \ ['link', [['LINK_RX.sv', 1, 2], ['LINK_RX.sv', 6, 1], ['TOP.sv', 5, 1]]],
      \ ['fifo', [['fifo.sv', 1, 1], ['TOP.sv', 4, 1]]],
      \ ['i', [['LINK_RX.sv', 3, 1], ['LINK_RX.sv', 9, 1], ['LINK_RX.sv', 12, 1]]],
      \ ['i', [['LINK_RX.sv', 5, 1], ['LINK_RX.sv', 5, 2], ['LINK_RX.sv', 5, 3], ['LINK_RX.sv', 6, 1]]],
      \ ['i', [['LINK_RX.sv', 10, 1], ['LINK_RX.sv', 10, 2], ['LINK_RX.sv', 10, 3], ['LINK_RX.sv', 10, 4], ['LINK_RX.sv', 10, 5]]]]
  let s:list = sort(map(copy(s:places), '[v:val[0], v:val[1], s:col(v:val, s:old) + 1]'))
  let s:renamed = s:want(s:old, 'zz_new', s:places)
  for s:from in s:places
    let s:name = s:old . ' from ' . join(s:from, ':')
    call TEqual(s:gr(s:from, s:old, s:list), s:list, 'gr: ' . s:name)
    call s:at(s:from, s:old)
    silent LspGotoDefinition
    call TEqual([expand('%:t'), line('.'), col('.')], [s:places[0][0], s:places[0][1], s:col(s:places[0], s:old) + 1], 'gd: ' . s:name)
    let s:out = s:rename(s:from, s:old, 'zz_new')
    call TEqual(s:texts(), s:renamed, 'rename: ' . s:name . ', ' . s:out)
    if s:from ==# s:places[-1]
      call s:compiles(s:name, 'TOP')
    endif
    call s:restore()
  endfor
endfor

" --- the name of an instance, spelled like its module or interface ------------------
for [s:old, s:from, s:edits] in [
      \ ['fifo', ['TOP.sv', 4, 2], ["  fifo zz_new (.d (clk), .q (cfg));", '  initial $display("%b", zz_new.q);']],
      \ ['fifo', ['TOP.sv', 7, 1], ["  fifo zz_new (.d (clk), .q (cfg));", '  initial $display("%b", zz_new.q);']],
      \ ['link', ['TOP.sv', 3, 2], ['  link zz_new ();', '  LINK_RX u_rx (.link (zz_new), .clk (cfg), .y (y));',
      \   '  LINK_TX u_tx (.link (zz_new), .clk (cfg));']]]
  let s:out = s:rename(s:from, s:old, 'zz_new')
  let s:now = s:texts()
  call TEqual(filter(copy(s:now[-1]), 'v:val =~# "zz_new"'), s:edits, 'instance: ' . join(s:from, ':') . ', ' . s:out)
  call TEqual(s:now[: -2], s:texts[: -2], 'instance: no other file: ' . join(s:from, ':'))
  call s:restore()
endfor
call TDone('test_rename_same_name')
