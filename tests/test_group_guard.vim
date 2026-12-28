execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('group')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 750m
let s:base = getline(1,'$')
function! s:blocked(label, pattern) abort
  let l:before = getline(1,'$')
  call cursor(1,1)
  call cavim#config_set({'test_confirms': [1]})
  messages clear
  ConnectGroup U_ISP.out U_DMA.in isp
  call TMatch(execute('messages'), a:pattern, a:label . ' warning')
  call TEqual(getline(1,'$'), l:before, a:label . ' unchanged')
  call TEqual(g:cavim.test_confirms, [1], a:label . ' stopped before apply')
endfunction
call setline(10, '    DMA U_DMA(1,2,3);')
call s:blocked('ordered', 'positional\|incomplete design')
call setline(10, '    DMA U_DMA(.*);')
call s:blocked('wildcard', 'wildcard\|incomplete design')
call setline(10, '    DMA U_DMA(.in_data(), .in_data());')
call s:blocked('duplicate', 'duplicate\|incomplete design')
call setline(10, '    DMA U_NOT_DMA();')
call s:blocked('unknown child', 'direct children')
call setline(10, s:base[9])
setlocal readonly
call s:blocked('read only', 'writable parent')
setlocal noreadonly
call append('$', ['module CHIP;', 'TOP U_A(); TOP U_B();', 'endmodule'])
" Wiring inside a module used twice changes both, and the preview says so:
" that is allowed.  New ports would be left open at the other
" user: still refused, here and across a boundary.
let s:shared = getline(1,'$')
call cursor(1,1)
call cavim#config_set({'test_confirms': [1]})
ConnectGroup U_ISP.out U_DMA.in isp
call TMatch(join(g:cavim_last_confirm_preview, "\n"), 'TOP has 2 instances, all of them get this wiring: CHIP.U_A, CHIP.U_B', 'shared parent announced')
call TMatch(join(getline(1,'$'),"\n"), '\.in_data(isp_data)', 'shared parent wired')
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call TEqual(getline(1,'$'), s:shared, 'shared parent undone')
call cursor(1,1)
call cavim#config_set({'test_confirms': [1]})
messages clear
ExportGroup U_ISP.out isp
call TMatch(execute('messages'), 'exactly one elaborated instance (TOP has 2, first CHIP.U_A)', 'export from a shared parent warning')
call TEqual(getline(1,'$'), s:shared, 'export from a shared parent unchanged')
call TEqual(readfile(expand('%:p')), s:base, 'never writes disk')
call deletebufline(bufnr('%'), len(s:base)+1, '$')
call setline(10, '    /* 中文 */ DMA #(.W(12)) U_DMA (.in_data(), .in_last());')
call append(1, ['`ifdef CV_INACTIVE', '    wire untouched;', '`endif'])
call cavim#config_set({'test_confirms': [1]})
ConnectGroup U_ISP.out U_DMA.in isp
call TMatch(join(getline(1,'$'),"\n"), '中文 .\{-}U_DMA (\.in_data(isp_data), \.in_last(isp_last),\n        \.in_ready(isp_ready),\n        \.in_valid(isp_valid));\n', 'multibyte anchors')
call TMatch(join(getline(1,'$'),"\n"), '`ifdef CV_INACTIVE\n    wire untouched;\n`endif', 'inactive text intact')
call TDone('test_group_guard')
