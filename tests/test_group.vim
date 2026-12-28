execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('group')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 750m
let s:disk = readfile(expand('%:p'))
call setline(9, getline(9) . ' // user edit')
let s:before = getline(1, '$')
function! s:preview() abort
  return join(get(g:, 'cavim_last_confirm_preview', []), "\n")
endfunction
function! s:text() abort
  return join(getline(1, '$'), "\n")
endfunction
call TEqual(cavim#cmdline#translate('connectgroup U_ISP.out U_DMA.in isp'), 'ConnectGroup U_ISP.out U_DMA.in isp', 'alias')
call TEqual(cavim#group#complete('U_', '', 0), ['U_ISP.', 'U_OTHER.', 'U_DMA.', 'U_DDR.'], 'completes the instances')
call TEqual(cavim#group#complete('U_ISP.o', '', 0), ['U_ISP.out'], 'completes the prefix')
call TEqual(cavim#group#complete('U_NO.o', '', 0), [], 'no such instance')
for s:cmd in ['CvConnectGroup', 'CvConnectExport', 'CvConnectCheck']
  messages clear
  execute s:cmd
  call TMatch(execute('messages'), '\cusage:\= :' . s:cmd, s:cmd . ' alone: how to call it')
endfor
messages clear
CvConnectCheck U_ISP.out U_DAM.in
call TMatch(execute('messages'), 'U_DAM is not one of the direct children of TOP: U_ISP, U_OTHER, U_DMA, U_DDR', 'a wrong name: the right ones')
call cavim#config_set({'test_confirms': [0]})
ConnectGroup U_ISP.out U_DMA.in isp
call TEqual(getline(1, '$'), s:before, 'cancel preserves unsaved changes')
call TMatch(s:preview(), 'U_ISP.out_ready <- isp_ready <- TOP.U_DMA.in_ready', 'reverse ready')
call TMatch(s:preview(), 'out_dbg.*unmatched', 'unmatched output group')
call TMatch(s:preview(), 'in_keep.*unmatched', 'unmatched input group')
call TFalse(s:preview() =~# 'outside_data', 'exact prefix')
call cavim#config_set({'test_confirms': [1]})
ConnectGroup U_ISP.out U_DMA.in isp
call TMatch(s:text(), 'wire \[11:0\] isp_data;', 'elaborated width')
call TMatch(s:text(), '\.out_valid(isp_valid /\* preserve \*/ )', 'open with comment')
call TMatch(s:text(), '\.in_valid(isp_valid)', 'new named port')
call TMatch(s:text(), '\.out_last(isp_last)', 'last forward')
call TMatch(s:text(), 'U_OTHER(); // user edit', 'other instance untouched')
call TEqual(readfile(expand('%:p')), s:disk, 'no disk write')
call TEqual(match(getline(1,'$'), '\s\+$'), -1, 'no trailing whitespace after insertion')
let s:after = getline(1,'$')
call cavim#config_set({'test_confirms': [1]})
ConnectGroup U_ISP.out U_DMA.in isp
call TEqual(getline(1, '$'), s:after, 'repeat no-op')
call TMatch(s:preview(), 'connected', 'already wired')
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call TEqual(getline(1, '$'), s:before, 'undo group')
call cavim#config_set({'test_confirms': [1,1]})
ConnectGroup U_ISP.out U_DMA.in busy
call TMatch(s:preview(), 'name in use / possible driver', 'existing driver')
call TEqual(getline(1,'$'), s:before, 'blocked driver')
ConnectGroup U_ISP.bad U_DMA.wrong check
call TMatch(s:preview(), 'direction conflict', 'output pair refused')
call TMatch(s:preview(), 'type conflict', 'signed conflict')
call TMatch(s:preview(), 'width conflict', 'width conflict')
call TEqual(getline(1,'$'), s:before, 'no partial application')
call cavim#config_set({'test_confirms': [2,3,1,1], 'test_selects': [1,0]})
ConnectGroup U_ISP.bad U_DMA.wrong check
call TMatch(s:preview(), '1/4 selected, 0 conflicts  folded', 'fold excluded fields')
call TMatch(s:text(), 'wire check_ok;', 'only compatible fields')
call TFalse(s:text() =~# 'check_dir', 'no rejected fields')
ConnectUndo
call TEqual(getline(1,'$'), s:before, 'undo selection')
call cavim#config_set({'test_confirms': [2,1,1], 'test_selects': [2,3,5,0]})
ConnectGroup U_ISP.out U_DMA.in picked
call TMatch(s:text(), 'wire \[11:0\] picked_data;', 'first selected')
call TMatch(s:text(), 'wire picked_ready;', 'second selected')
call TFalse(s:text() =~# 'picked_last\|picked_valid', 'unselected omitted')
ConnectUndo
call setline(6, '        .out_ready(busy_valid),')
let s:existing = getline(1,'$')
call cavim#config_set({'test_confirms': [1]})
ConnectGroup U_ISP.out U_DMA.in isp
call TMatch(s:preview(), 'existing connection: busy_valid', 'old mapping shown')
call TEqual(getline(1,'$'), s:existing, 'no overwrite')
call setline(6, s:before[5])
call cavim#config_set({'test_confirms': [1,1], 'test_selects': [1,1], 'test_inputs': ['dma_axi']})
let s:src = bufnr('%')
Interface U_DMA U_DDR
call TTrue(!empty(maparg('gC','n')), 'pair table group action')
normal gC
call TEqual(bufname('%'), 'CavimInterface', 'back to pair')
call TMatch(s:preview(), 'axi_mst_bresp <- dma_axi_bresp <- TOP.U_DDR.axi_slv_bresp', 'response channel')
call TMatch(s:preview(), 'axi_mst_awready <- dma_axi_awready', 'AXI ready')
call TMatch(s:preview(), 'axi_mst_awaddr -> dma_axi_awaddr', 'AXI address')
call TMatch(s:text(), 'dma_axi_awaddr', 'pair refreshed')
normal q
call TEqual(bufnr('%'), s:src, 'source active')
call TMatch(s:text(), 'wire \[31:0\] dma_axi_awaddr;', 'AXI width')
call TMatch(s:text(), '\.axi_slv_bresp(dma_axi_bresp)', 'exact suffix')
ConnectUndo
call TEqual(getline(1,'$'), s:before, 'undo AXI')
call TDone('test_group')
