" The instances of a module that is used thousands of times come in groups
" (what one statement makes below one chain of modules, said once); Vim took
" half a second to decode them one by one.  Same entries, same order; and an
" older server, which knows only the long form, still works.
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
  for l:items in [[], ['GATE'], ['parent:LANE'], ['parent:LANE', 'LANE'], ['TOP.u_b'], ['NONE']]
    call cavim#index#invalidate()
    let l:want = s:long(l:items)
    let l:got = cavim#index#get(s:uri, l:items)
    for l:e in l:want.instances | call remove(l:e, 'params') | endfor
    call TEqual(map(copy(l:got.instances), 'filter(copy(v:val), "v:key !=# ''params''")'), l:want.instances,
          \ a:what . ': the entries of ' . string(l:items) . ' in their order')
    call TEqual(map(['complete', 'nodes', 'unresolved', 'roots'], 'l:got[v:val]'),
          \ map(['complete', 'nodes', 'unresolved', 'roots'], 'l:want[v:val]'), a:what . ': the rest of the answer')
  endfor
endfunction
call s:compare('compact')
call TTrue(exists('*cavim#index#groups'), 'answers in groups')
let s:g = cavim#index#groups(s:uri, ['GATE'])
call TEqual([len(s:g.groups), sort(map(copy(s:g.groups), 'len(v:val.names)'), 'n')], [4, [2, 2, 2, 4]], 'one group per place in the source')

" What the user gets from them.
function! s:asked(cmd) abort
  let g:cavim_last_select = []
  call cavim#config_set({'test_selects': [-1]})
  unlet! w:cavim_inst_path
  execute a:cmd
  return g:cavim_last_select
endfunction
function! s:commands() abort
  let l:out = []
  for [l:file, l:line] in [['gate.sv', 2], ['lane.sv', 3], ['lane.sv', 7], ['top.sv', 2]]
    execute 'edit' fnameescape(s:dir . '/' . l:file)
    call TWaitForServer()
    for l:cmd in ['CvPath', 'CvWidth']
      call cursor(l:line, 1)
      call add(l:out, [l:file, l:line, l:cmd, s:asked(l:cmd)])
    endfor
  endfor
  call popup_clear(1)
  return l:out
endfunction
let s:new = s:commands()
call TEqual(s:new[1], ['gate.sv', 2, 'CvWidth', map(filter(s:long(['GATE']).instances, 'v:val.module_name ==# "GATE"'),
      \ 'v:val.hierarchical_path')], 'CvWidth offers every gate, in the order of the hierarchy')
call TEqual(len(s:new[0][3]), 10, 'CvPath too')

" An older server: it does not know the third argument.
let s:old = tempname()
call mkdir(s:old . '/autoload/cavim', 'p')
call writefile(['function! cavim#lsp#execute(command, args) abort',
      \ '  let g:asked = a:args',
      \ '  let l:r = cavim#lsp#rpc("workspace/executeCommand", {"command": a:command,'
      \   . ' "arguments": a:command =~# "instanceIndex" ? a:args[:1] : a:args})',
      \ '  return has_key(l:r, "error") ? {"ok": 0, "error": l:r.error.message} : {"ok": 1, "result": l:r.result}',
      \ 'endfunction'], s:old . '/autoload/cavim/lsp.vim')
execute 'source' fnameescape(s:old . '/autoload/cavim/lsp.vim')
execute 'edit' fnameescape(s:dir . '/top.sv')
call s:compare('older server')
call cavim#index#invalidate()
call TEqual(s:commands(), s:new, 'older server: the commands offer the same')
call TDone('test_index_groups')
