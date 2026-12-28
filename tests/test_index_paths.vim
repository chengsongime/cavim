" A path is all that :CvPath and K want to know of a module's instances: the
" server says those alone, in one string.  Vim took a second for a cell with
" fifty thousand of them when it put them together itself.  The same paths in the
" same order as the long answer has; and from an older server too.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('index_groups')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()

function! s:long(items) abort
  return cavim#lsp#execute('lazyverilog.instanceIndex', [s:uri, join(a:items, "\n")]).result
endfunction
for s:i in range(300)
  let s:r = s:long([])
  if type(s:r) == v:t_dict && !get(s:r, 'parsing', 0) && len(s:r.instances) == 14 | break | endif
  sleep 50m
endfor
call TEqual(len(s:r.instances), 14, 'the whole design')

function! s:compare(what) abort
  for l:module in ['GATE', 'LANE', 'TOP', 'NONE']
    call cavim#index#invalidate()
    let l:want = s:long([l:module])
    let l:got = cavim#index#module(s:uri, l:module)
    call TEqual(cavim#index#ordered_paths(l:got, l:got.groups), map(copy(l:want.instances), 'v:val.hierarchical_path'),
          \ a:what . ': the paths of ' . l:module . ' in their order')
    call TEqual(map(['complete', 'nodes', 'unresolved', 'roots'], 'l:got[v:val]'),
          \ map(['complete', 'nodes', 'unresolved', 'roots'], 'l:want[v:val]'), a:what . ': the rest of the answer')
    let l:paths = []
    for l:g in l:got.groups
      call TEqual(l:g.module_name, l:module, a:what . ': of this module alone')
      let l:paths += map(cavim#index#paths(l:got, l:g), '[l:g.modules[0], l:g.files[0], v:val]')
    endfor
    call TEqual(sort(l:paths), sort(map(copy(l:want.instances), '[v:val.modules[0], v:val.files[0], v:val.hierarchical_path]')),
          \ a:what . ': below the root of each')
  endfor
endfunction
call s:compare('paths')
let s:got = cavim#index#module(s:uri, 'GATE')
call TTrue(len(s:got.groups) == 1 && !has_key(s:got.groups[0], 'names'), 'one group below the one top')

" Groups that come one after the other, and those that do not.
let s:two = [{'paths': ['c', 'd'], 'at': [2, 3]}, {'paths': ['a', 'b'], 'at': [0, 1]}]
call TEqual(cavim#index#ordered_paths({}, s:two), ['a', 'b', 'c', 'd'], 'in the order of the hierarchy')
let s:two[0].at = [0, 2]
let s:two[1].at = [1, 3]
call TEqual(cavim#index#ordered_paths({}, s:two), ['c', 'a', 'd', 'b'], 'also when they are mixed')

" What K asks for: on an instance nothing about all the places of its module.
let s:asked = []
let s:stub = tempname()
call writefile(['function! cavim#lsp#execute(command, args) abort',
      \ '  call add(g:asked, [a:command, a:args])',
      \ '  let l:r = cavim#lsp#rpc("workspace/executeCommand", {"command": a:command, "arguments": a:args})',
      \ '  return has_key(l:r, "error") ? {"ok": 0, "error": l:r.error.message} : {"ok": 1, "result": l:r.result}',
      \ 'endfunction'], s:stub)
execute 'source' fnameescape(s:stub)
function! s:width(file, pattern) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  call TWaitForServer()
  call cavim#index#invalidate()
  call cavim#config_set({'test_selects': [0]})
  unlet! w:cavim_inst_path
  call cursor(1, 1)
  call search(a:pattern)
  let g:asked = []
  let g:cavim_last_select = []
  CvWidth
  call popup_clear(1)
  silent! only
  return [map(filter(copy(g:asked), 'v:val[0] =~# "instanceIndex"'), 'v:val[1][1]'), g:cavim_last_select]
endfunction
let s:w = s:width('lane.sv', 'GATE')
call TEqual(s:w[0], ['parent:LANE'], 'on an instance: those in this module')
let s:w = s:width('gate.sv', 'input\|output')
call TEqual(s:w[0], ['parent:GATE', 'GATE'], 'on a port: the places of the module too')
call TEqual(s:w[1], map(filter(s:long(['GATE']).instances, 'v:val.module_name ==# "GATE"'), 'v:val.hierarchical_path'),
      \ 'all of them, in the order of the hierarchy')

" An older server: it does not know the last argument.
call writefile(map(readfile(s:stub), {_, l -> substitute(l, '"arguments": a:args', '"arguments": a:command =~# "instanceIndex" ? a:args[:2] : a:args', '')}), s:stub)
execute 'source' fnameescape(s:stub)
execute 'edit' fnameescape(s:dir . '/top.sv')
call s:compare('older server')
call TDone('test_index_paths')
