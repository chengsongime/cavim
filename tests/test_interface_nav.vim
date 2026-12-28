" gd, gr and completion through an interface: the members of a struct behind
" it, its instances and its modports.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('interface_nav')
execute 'edit' fnameescape(s:dir . '/core.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))

" The place of pat (cursor at \zs) in file.
function! s:at(file, pat) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  call cavim#lsp#wait_parsed(bufnr('%'))
  call cursor(1, 1)
  call TTrue(search(a:pat, 'cW') > 0, a:file . ': ' . a:pat)
endfunction

" The index can lag behind the start: ask until the answer is there.
function! s:gd(file, pat) abort
  for l:i in range(200)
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
  for l:i in range(200)
    call s:at(a:file, a:pat)
    let l:win = win_getid()
    call setloclist(0, [])
    silent LspShowReferences
    let l:list = sort(map(getloclist(0), '[fnamemodify(bufname(v:val.bufnr), ":t"), v:val.lnum, v:val.col]'))
    call win_gotoid(l:win)
    lclose
    if l:list ==# sort(copy(a:want)) | break | endif
    sleep 50m
  endfor
  return l:list
endfunction

" ---- struct members behind an interface ----------------------------------------
call TEqual(s:gd('core.sv', 'info\.\zseop'), ['gpu_pkg.sv', 4, 17, 'eop'], 'gd: a field of a package type')
call TEqual(s:gd('leaf.sv', '= in_bus\[0\]\.data\.\zsinfo'), ['wb_if.sv', 6, 19, 'info'], "gd: of the interface's own type")
let s:want = [['gpu_pkg.sv', 3, 17], ['leaf.sv', 5, 28], ['leaf.sv', 5, 55], ['core.sv', 14, 36]]
call TEqual(s:gr('core.sv', 'info\.\zsuuid', s:want), sort(copy(s:want)), 'gr: the field and its uses')

function! s:offered(line) abort
  call s:at('core.sv', 'assign o_eop')
  call append(line('.'), a:line)
  call cursor(line('.') + 1, 1)
  call cavim#lsp#wait_parsed(bufnr('%'))
  let l:reply = cavim#lsp#rpc('textDocument/completion', {'textDocument': {'uri': cavim#lsp#buffer_uri()},
        \ 'position': {'line': line('.') - 1, 'character': strlen(a:line)}})
  edit!
  return sort(map(copy(l:reply.result.items), 'v:val.label'))
endfunction
call TEqual(s:offered('  assign o_x = sum_if.data.'), ['info', 'tag'], 'completion: the fields')
call TEqual(s:offered('  assign o_x = sum_if.data.info.'), ['eop', 'uuid'], 'completion: a level deeper')

" ---- instances and modports ----------------------------------------------------
let s:want = [['core.sv', 6, 18], ['core.sv', 10, 15], ['core.sv', 13, 19], ['core.sv', 14, 19]]
call TEqual(s:gr('core.sv', ' \zssum_if ()', s:want), sort(copy(s:want)), 'gr: an interface instance, from its declaration')
call TEqual(s:gr('core.sv', '(\zssum_if\.master', s:want), sort(copy(s:want)), 'gr: and from a use')
call TEqual(s:gd('core.sv', '(\zssum_if\.master'), ['core.sv', 6, 18, 'sum_if'], 'gd: to the name of the instance')
let s:want = [['wb_if.sv', 12, 11], ['leaf.sv', 3, 9], ['core.sv', 10, 22]]
call TEqual(s:gr('wb_if.sv', 'modport \zsmaster', s:want), sort(copy(s:want)), 'gr: a modport')

" ---- K ---------------------------------------------------------------------------
function! s:hover(file, pat) abort
  call s:at(a:file, a:pat)
  call popup_clear()
  silent LspHover
  for l:i in range(100)
    if !empty(popup_list()) | break | endif
    sleep 20m
  endfor
  let l:text = empty(popup_list()) ? [] : getbufline(winbufnr(popup_list()[0]), 1, '$')
  call popup_clear()
  return join(l:text, "\n")
endfunction
call TMatch(s:hover('leaf.sv', '\zsin_bus \['), 'wb_if\.slave \[`NAV_LANES\]', 'K: an array of interface ports')
call TMatch(s:hover('core.sv', '= \zssum_if\.data'), 'wb_if #(\.W(4))', 'K: an interface instance')
call TMatch(s:hover('core.sv', '\zswb_if #(.W(4)) sum_if'), 'interface wb_if\_.*modport slave (valid, data)', 'K: an interface')

" ---- a macro of the filelist ---------------------------------------------------
call TEqual(s:gd('leaf.sv', '`\zsNAV_LANES'), ['design.f', 2, 9, 'NAV_LANES'], 'gd: the +define+ of the filelist')
call TTrue(empty(filter(getbufinfo(), 'v:val.name =~# "unnamed_buffer"')), 'gd: no buffer of a made-up name')

call TDone('test_interface_nav')
