" :connect on a design with a branch the server cannot expand (E203
" hit E1531 after 563 child queries): the search goes on, the
" branch and its reason are reported, the picker says the list may be
" short, the preview warns, and the connection still works.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
" The rename round adds messages: keep Vim's -- More -- pager (which would
" wait for a key on the headless screen) out of the way.
set nomore

let s:dir = TCopyFixture('connect_unresolved')
execute 'edit' s:dir . '/top.sv'
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  let s:r = cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri(), 'lazy'])
  let s:mods = s:r.ok && type(s:r.result) == v:t_dict ? get(s:r.result, 'modules', {}) : {}
  if has_key(s:mods, 'src') && has_key(s:mods, 'dst') && has_key(s:mods, 'wrap')
    break
  endif
  sleep 100m
endfor

" ---- unknown module: refused before searching, no Vim error -----------------
" (While the project is read it says that instead: test_connect_indexing.)
for s:i in range(300)
  if cavim#inst#absent('ghost_target') !~# 'still being indexed' | break | endif
  sleep 100m
endfor
messages clear
let s:err = ''
try
  call cavim#connect#start('src', 'ghost_target')
catch
  let s:err = v:exception
endtry
call TEqual(s:err, '', 'unknown module: no Vim error')
call TMatch(execute('messages'), "module 'ghost_target' not found", 'unknown module refused')

" ---- no instance found: the reason names the unexpanded branch ---------------
call cavim#config_set({'test_selects': [0, 'o_data'], 'test_confirms': [], 'test_inputs': []})
messages clear
let s:err = ''
try
  call cavim#connect#start('src', 'lonely')
catch
  let s:err = v:exception
endtry
call TEqual(s:err, '', 'no instance: no Vim error')
call TMatch(execute('messages'), "no instances of 'lonely' found; 1 branch(es) not expanded: "
      \ . "top\\.u_wrap\\.u_ghost: module 'ghost' not found", 'no instance: branch and reason given')

" ---- found elsewhere: the search goes on and the connection is made ----------
" First stop at the destination picker to see what it lists.
call cavim#config_set({'test_selects': [0, 'o_data', -1], 'test_confirms': [], 'test_inputs': []})
call cavim#connect#start('src', 'dst')
call TMatch(string(get(g:, 'cavim_last_select', [])), 'u_dst\s*(top\.u_dst)', 'other branches still searched')
call TMatch(get(g:, 'cavim_last_select_prompt', ''), 'search incomplete, 1 branch(es) not expanded',
      \ 'picker says the list may be short')
" Then the whole way; the recommended wire src_data is renamed w_link (e).
call cavim#config_set({'test_selects': [0, 'o_data', 0, 'i_data'], 'test_confirms': [2, 1],
      \ 'test_inputs': ['w_link']})
messages clear
let s:err = ''
try
  call cavim#connect#start('src', 'dst')
catch
  let s:err = v:exception
endtry
call TEqual(s:err, '', 'no Vim error (was E1531)')
call TEqual([g:cavim.test_selects, g:cavim.test_confirms, g:cavim.test_inputs],
      \ [[], [], []], 'all answers used')
let s:msgs = execute('messages')
call TMatch(s:msgs, "1 branch(es) not expanded: top\\.u_wrap\\.u_ghost: module 'ghost' not found",
      \ 'unexpanded branch and its reason reported')
call TMatch(join(get(g:, 'cavim_last_confirm_preview', []), "\n"),
      \ '\[WARN\] instance search incomplete: 1 branch(es) not expanded', 'preview warns')
call TMatch(s:msgs, 'Connect: applied', 'connection made')
silent! wall
let s:t = join(readfile(s:dir . '/top.sv'), "\n")
call TMatch(s:t, '\.o_data\s*(w_link)', 'u_src connected')
call TMatch(s:t, '\.i_data\s*(w_link)', 'u_dst connected')

call TDone('test_connect_unresolved')
