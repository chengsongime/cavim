" K in an RtlTree whose root is no top: a row below a
" generate block has its values, one that is not elaborated says why.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = TCopyFixture('width_tree')
execute 'edit' fnameescape(s:dir . '/mid.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  if has_key(cavim#width#query(cavim#lsp#buffer_uri(), ['top.u_mid.g_big.u_wide']), 'top.u_mid.g_big.u_wide') | break | endif
  sleep 100m
endfor
RtlTree
call win_gotoid(cavim#ui#window_for_buffer(cavim#ui#find_buffer('CavimRtlTree')))
call TTrue(search('(u_leaf)', 'w') > 0, 'row of u_leaf')
messages clear
normal K
call TEqual(len(popup_list()), 1, 'a popup')
let s:text = join(getbufline(winbufnr(popup_list()[0]), 1, '$'), "\n")
call TMatch(s:text, '^mid\.g_small\.u_leaf (leaf)', 'with the generate block')
call TMatch(s:text, 'W: default 8 -> override 4 -> 4', 'its values')
call popup_clear(1)
call TTrue(search('(u_wide)', 'w') > 0, 'row of u_wide')
normal K
call TEqual(popup_list(), [], 'no popup')
call TMatch(execute('messages'), 'CvWidth: mid\.u_wide is not elaborated: this tree starts at mid, which is no top, with its default parameters', 'the reason')
call TDone('test_width_tree')
