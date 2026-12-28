" :RtlTree / :RtlTreeReverse — rendering, layout, jump.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" --- pure layout with align ------------------------------------------------
let s:rows = [
      \ {'guide': '', 'name': 'top', 'inst': '', 'file': '[a.sv]', 'marker': ''},
      \ {'guide': '├─ ', 'name': 'leaf', 'inst': '(u0)', 'file': '[b.sv]', 'marker': ''},
      \ ]
let [s:lines, s:spans] = cavim#tree#layout(s:rows, 1)
call TEqual(len(s:lines), 2, 'layout row count')
let s:pad0 = strdisplaywidth(strpart(s:lines[0], 0, stridx(s:lines[0], '[a.sv]')))
let s:pad1 = strdisplaywidth(strpart(s:lines[1], 0, stridx(s:lines[1], '[b.sv]')))
call TEqual(s:pad0, s:pad1, 'aligned file columns (display width)')
call TTrue(stridx(s:lines[1], '(u0)') > stridx(s:lines[1], 'leaf'), 'instance column after module name')
call TTrue(len(s:spans[0]) > 0 && len(s:spans[1]) > 0, 'spans produced')
let [s:lines_na, s:spans_na] = cavim#tree#layout(s:rows, 0)
call TMatch(s:lines_na[1], '^├─ leaf (u0)\s\+\[b.sv\]$', 'unaligned layout')

" --- real RtlTree ------------------------------------------------------------
let s:dir = TCopyFixture('rtltree')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 600m

call cavim#tree#open(0, 1)
let s:tb = cavim#ui#find_buffer('CavimRtlTree')
call TTrue(s:tb > 0, 'tree buffer created')
let s:tree = getbufline(s:tb, 1, '$')
call TEqual(len(s:tree), 6, 'tree has header 3 + 3 nodes')
call TEqual(s:tree[0], 'RtlTree (Depth: 2 / Instance: 3)', 'tree header')
call TMatch(s:tree[3], '^m_top\s\+\[.*m_top\.sv\]$', 'root row')
call TMatch(s:tree[4], '^├─ m_leaf (u_leaf_a)\s\+\[.*m_leaf\.sv\]$', 'child row a')
call TMatch(s:tree[5], '^└─ m_leaf (u_leaf_b)\s\+\[.*m_leaf\.sv\]$', 'child row b')
call TTrue(cavim#ui#window_for_buffer(s:tb) > 0, 'tree window visible')

" fold expression
call win_execute(cavim#ui#window_for_buffer(s:tb), 'let g:tree_fd = foldlevel(5)')
call TTrue(get(g:, 'tree_fd', -1) >= 1, 'tree row has fold depth')
call TEqual(cavim#tree#foldexpr(), '0', 'foldexpr on source buffer returns 0')

" jump from the tree row for u_leaf_a
call win_gotoid(cavim#ui#window_for_buffer(s:tb))
call cursor(5, 1)
call cavim#tree#jump('')
call TEqual(expand('%:t'), 'm_leaf.sv', 'jump opened m_leaf.sv')
call TTrue(line('.') == 1, 'jump placed cursor at definition line')


" --- outside an RTL source the reason is given ----------------------------------
let s:prev = bufnr('%')
enew
setlocal buftype=nofile
messages clear
RtlTree
call TMatch(execute('messages'), 'RtlTree: this window is not a Verilog/SystemVerilog buffer; run it from an RTL source window',
      \ 'unnamed scratch buffer')
execute 'edit' fnameescape(s:dir . '/notes.txt')
messages clear
RtlTree
call TMatch(execute('messages'), 'RtlTree: notes\.txt is not a Verilog/SystemVerilog buffer', 'text file named')
call TFalse(execute('messages') =~# 'no hierarchy found', 'old message gone')
execute 'buffer' s:prev

call TDone('test_tree')
