" With [design].top set :CvWidth and K offer its instances only, as :CvPath
" does, not those of a top nobody builds.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = TCopyFixture('connect_tops')
execute 'edit' fnameescape(s:dir . '/leaf.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  if has_key(cavim#width#query(cavim#lsp#buffer_uri(), ['top.u_core.u_src']), 'top.u_core.u_src') | break | endif
  sleep 100m
endfor
function! s:shown() abort
  let l:text = empty(popup_list()) ? [''] : getbufline(winbufnr(popup_list()[0]), 1)
  call popup_clear(1)
  return l:text[0]
endfunction

let g:cavim.test_selects = []
unlet! g:cavim_last_select
call search('^module core')
CvWidth
call TFalse(exists('g:cavim_last_select'), 'one instance in the top: nothing to choose')
call TEqual(s:shown(), 'top.u_core (core)', 'the module around the cursor')
call search('u_src')
CvWidth
call TEqual(s:shown(), 'top.u_core.u_src (src)', 'the instance at the cursor')
call search('^module src')
CvWidth
call TFalse(exists('g:cavim_last_select'), 'nothing to choose here either')
call TEqual(s:shown(), 'top.u_core.u_src (src)', 'a module further down')

" No top set: all of them.
call writefile(filter(readfile(s:dir . '/lazyverilog.toml'), 'v:val !~# "^top"'), s:dir . '/lazyverilog.toml')
call cavim#config_changed(s:dir . '/lazyverilog.toml')
for s:i in range(100)
  if has_key(cavim#width#query(cavim#lsp#buffer_uri(), ['top.u_core.u_src']), 'top.u_core.u_src') | break | endif
  sleep 100m
endfor
let g:cavim.test_selects = [0]
CvWidth
call TEqual(g:cavim_last_select, ['axi_top.u_core.u_src', 'top.u_core.u_src'], 'without a top: both')
call TDone('test_width_tops')
