" :CvWidth and K do not ask which of the instances is meant when all of them
" have the same values, as below two equal dies.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = TCopyFixture('two_dies')
execute 'edit' fnameescape(s:dir . '/die.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:path = 'board.g_die[0].u_die.u_same'
for s:i in range(100)
  if has_key(cavim#width#query(cavim#lsp#buffer_uri(), [s:path]), s:path) | break | endif
  sleep 100m
endfor
function! s:shown() abort
  let l:text = empty(popup_list()) ? [''] : getbufline(winbufnr(popup_list()[0]), 1)
  call popup_clear(1)
  return l:text[0]
endfunction

let g:cavim.test_selects = []
unlet! g:cavim_last_select
call search('u_same')
CvWidth
call TFalse(exists('g:cavim_last_select'), 'the same values in both dies: no question')
call TEqual(s:shown(), s:path . ' (leaf), 1 more with the same values', 'the popup says that there is another one')

let g:cavim.test_selects = [1]
call search('u_other')
CvWidth
call TEqual(get(g:, 'cavim_last_select', []), ['board.g_die[0].u_die.u_other', 'board.g_die[1].u_die.u_other'],
      \ 'a parameter differs: asks')
call TEqual(s:shown(), 'board.g_die[1].u_die.u_other (leaf)', 'the one that was chosen, no word of others')
call TDone('test_width_alike')
