" The only clock of a module is found also when it has controls of
" clocks (dla_clk_ovr_on_sync), and the crossing check takes place.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('group_clock')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
call cursor(search('U_SRC'), 1)
function! s:header(args) abort
  execute 'CvCheckGroup' a:args
  let l:line = getline(1)
  if bufname('%') ==# 'CavimCheckGroup'
    normal q
  endif
  return l:line
endfunction
call TMatch(s:header('U_SRC.out U_DST.in'), 'clocks net:core / net:bus | CDC plan required', 'controls are no clocks, clk_core is one')
call TMatch(s:header('U_SRC.out U_TWO.in'), 'clocks net:core / unknown', 'two clocks stay unknown')

" One signal: the preview says it, too.
function! s:preview_of(from, to) abort
  call cavim#config_set({'test_selects': [], 'test_inputs': [], 'test_confirms': [0]})
  let g:cavim_last_confirm_preview = []
  execute 'CvConnect' a:from a:to
  return join(filter(copy(g:cavim_last_confirm_preview), 'v:val =~# "^! clock"'), '|')
endfunction
call TEqual(s:preview_of('TOP.U_SRC.out_data', 'TOP.U_DST.in_data'),
      \ '! clock core -> bus: another clock domain, and no synchronizer is on the way', 'CvConnect: said in the preview')
call TEqual(s:preview_of('TOP.U_SRC.out_data', 'TOP.U_TWO.in_data'), '', 'nothing said of what is not known')
call TDone('test_group_clock')
