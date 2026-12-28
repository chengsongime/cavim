" :Connect in a design with a legal recursive module that is not elaborated
" (as in CVA6): the recursion is a gap in the search only for what can be
" below it, and is said once, not for each of its places.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('connect_recursion_text')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  let s:idx = cavim#index#groups(cavim#lsp#buffer_uri(), ['popcount'])
  " While the project is read there are four as well: the modules not read yet.
  if !get(s:idx, 'indexing', 0) && len(get(s:idx, 'unresolved', [])) == 4 | break | endif
  call cavim#index#invalidate()
  sleep 100m
endfor
call TEqual(uniq(sort(map(copy(s:idx.unresolved), 'v:val.reason'))), ["module 'popcount' instantiates itself"], 'the text answers')

function! s:connect(from, to, selects, confirms) abort
  call cavim#config_set({'test_selects': a:selects, 'test_confirms': a:confirms, 'test_inputs': []})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute 'Connect' a:from a:to
  return execute('messages')
endfunction

let s:msgs = s:connect('src', 'last_bit', [], [])
call TMatch(s:msgs, "4 branch(es) not expanded: top\\.u_count\\.u_a and 3 more: module 'popcount' instantiates itself",
      \ 'below it: said, with how often')
call TEqual(count(s:msgs, 'instantiates itself'), 1, 'once')

let s:msgs = s:connect('src', 'dst', ['o_data', 'i_data'], [1])
call TTrue(s:msgs !~# 'not expanded\|incomplete', 'elsewhere: no word of it: ' . s:msgs)
call TEqual(g:cavim.test_selects, [], 'the only instance of each is taken, no menu for it')
call TTrue(join(g:cavim_last_confirm_preview, "\n") !~# 'incomplete', 'nor in the preview')
call TMatch(s:msgs, 'Connect: applied', 'connected')

" The error that stops the elaboration is in a module that top does not have:
" top is elaborated and the recursion ends.
let s:dir = TCopyFixture('connect_recursion')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready for the other project')
for s:i in range(100)
  let s:idx = cavim#index#groups(cavim#lsp#buffer_uri(), ['popcount', 'src'])
  if !get(s:idx, 'indexing', 0) && !empty(get(s:idx, 'groups', [])) && empty(get(s:idx, 'unresolved', [0])) | break | endif
  call cavim#index#invalidate()
  sleep 100m
endfor
call TEqual(s:idx.unresolved, [], 'no gap where the recursion was elaborated to its end')
call TDone('test_connect_recursion')
