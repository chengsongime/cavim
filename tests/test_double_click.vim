" gvim: a double click on a row of the tree, of a report and of the favourites
" does what Enter does; the file opened has its short name.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
call cavim#config_set({'favorites_dir': tempname()})
let s:dir = TCopyFixture('rtltree')
execute 'cd' fnameescape(s:dir)
edit m_top.sv
call TTrue(TWaitForServer(), 'server ready')
let s:src = win_getid()
call cavim#tree#open(0, 1)
let s:tb = cavim#ui#find_buffer('CavimRtlTree')
function! s:double(pat) abort
  call search(a:pat, 'cw')
  call feedkeys("\<2-LeftMouse>", 'xt')
endfunction

call win_gotoid(cavim#ui#window_for_buffer(s:tb))
call s:double('(u_leaf_b)')
call TEqual([win_getid(), bufname('%')], [s:src, 'm_leaf.sv'], 'tree: the module, in the source window')
call search('i_clk')
CvFav
CvFavList
call TTrue(win_getid() != s:src, 'in the favourites')
let s:line = getbufline('m_leaf.sv', 1, '$')
call s:double('u_leaf_b\.')
call TEqual(bufname('%'), 'm_leaf.sv', 'favourites: the file')

call setqflist([], ' ', cavim#qf#report('Lint', 'two', [{'filename': 'm_top.sv', 'lnum': 1, 'text': '[a] x', 'user_data': {}},
      \ {'filename': 'm_top.sv', 'lnum': 2, 'text': '[a] y', 'user_data': {}}]))
copen
call s:double('\[a\] y')
call TEqual([bufname('%'), line('.')], ['m_top.sv', 2], 'report: the row clicked')
call TDone('test_double_click')
