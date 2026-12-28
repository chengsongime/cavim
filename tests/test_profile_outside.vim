" Another editor selects another profile: this one follows when it gets the
" focus or shows another file, and says so.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = TCopyFixture('profile')
let s:sel = s:dir . '/.cache/lazyverilog/profile'
execute 'edit' s:dir . '/rtl/chip.sv'
call TTrue(TWaitForServer(), 'server ready')
let g:cavim_last_notify = ''

" Widths of chip.u_leaf's ports as the server has them, waiting for a:want.
function! s:ports(want) abort
  for l:i in range(100)
    let l:u = cavim#width#query(cavim#lsp#buffer_uri(), ['chip.u_leaf'])
    let l:got = map(copy(get(get(l:u, 'chip.u_leaf', {}), 'ports', [])), 'v:val.name . ":" . get(v:val, "bits", "?")')
    if l:got == a:want
      break
    endif
    sleep 100m
  endfor
  return l:got
endfunction
call TEqual(s:ports(['i_data:8', 'o_data:8']), ['i_data:8', 'o_data:8'], 'the design of [design]')
RtlTree
let s:tree = cavim#ui#find_buffer('CavimRtlTree')
call TEqual(expand('%:t'), 'chip.sv', 'setup: in the source')
doautocmd FocusGained
call TEqual([cavim#ui#status_diag(), g:cavim_last_notify], ['', ''], 'nothing changed: nothing said')

call mkdir(fnamemodify(s:sel, ':h'), 'p')
call writefile(['syn'], s:sel)
doautocmd FocusGained
call TMatch(cavim#ui#status_diag(), '^ \[syn\]', 'the status line has the profile')
call TEqual(g:cavim_last_notify, 'Profile is now syn, selected in another editor; lint, VCS, SpyGlass and Verdi use it', 'said')
call TEqual(s:ports(['i_data:16', 'i_scan:1', 'o_data:16']), ['i_data:16', 'i_scan:1', 'o_data:16'], 'the server has it too')
for s:i in range(100)
  if match(getbufline(s:tree, 1, '$'), 'u_pads') > 0 | break | endif
  sleep 100m
endfor
call TTrue(match(getbufline(s:tree, 1, '$'), 'u_pads') > 0, 'and an open tree')
let g:cavim_last_notify = ''
doautocmd FocusGained
call TEqual(g:cavim_last_notify, '', 'said once')

" Without focus events: with the next file.
call writefile(['unit'], s:sel)
execute 'edit' s:dir . '/rtl/leaf.sv'
call TMatch(cavim#ui#status_diag(), '^ \[unit\]', 'another file: the status line')
call TMatch(g:cavim_last_notify, '^Profile is now unit, ', 'another file: said')
call writefile([''], s:sel)
execute 'edit' s:dir . '/rtl/chip.sv'
call TMatch(g:cavim_last_notify, '^Profile is now \[design\], ', 'back to [design]')

" The own choice is no news.
let g:cavim_last_notify = ''
CvProjectSwitch syn
call cavim#ui#close_preview()
doautocmd FocusGained
execute 'edit' s:dir . '/rtl/leaf.sv'
call TFalse(g:cavim_last_notify =~# 'Profile is now', 'own switch: ' . g:cavim_last_notify)
call TMatch(cavim#ui#status_diag(), '^ \[syn\]', 'own switch: the status line')
call TDone('test_profile_outside')
