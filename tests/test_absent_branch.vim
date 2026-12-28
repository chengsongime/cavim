" A signal in a generate branch that the chosen instance does not have: the
" message names the branch, not only that no signal was found.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('wave_shapes')
execute 'edit' fnameescape(s:dir . '/fifo.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#config_set({'favorites_dir': tempname()})

" :CvFav with the cursor on a name, in the window's instance PATH.
function! s:fav(path, pattern) abort
  call cavim#instpath#remember(win_getid(), bufnr('%'), 'FIFO', a:path)
  call cursor(1, 1)
  call search(a:pattern)
  CvFav
  return execute('1messages')
endfunction

let s:lane = 'CHIP.gen_lane[0].U_FIFO'
let s:single = 'CHIP.U_SINGLE'
call TMatch(s:fav(s:lane, '\<single;'), 'single is in the generate branch gen_single, which '
      \ . escape(s:lane, '.[]') . ' does not have', 'the declaration')
call TMatch(s:fav(s:lane, '\<single <= '), 'single is in the generate branch gen_single, which ', 'a use')
call TMatch(s:fav(s:single, '\<storage\[wptr'), 'storage is in the generate branch gen_multi, which '
      \ . escape(s:single, '.') . ' does not have', 'the other branch')
call TMatch(s:fav(s:single, '\<single <= '), 'Favourite added: .*U_SINGLE\.gen_single\.single', 'its own branch')
" Not a signal, and not in a missing branch.
call TMatch(s:fav(s:single, '\<posedge\>'), "no signal 'posedge' in ", 'a keyword of its own branch')

call TDone('test_absent_branch')
