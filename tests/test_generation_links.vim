" Functional interface groups survive expansion, declaration and connection.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('generation')
execute 'edit' fnameescape(s:dir . '/links.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 500m
let s:uri = cavim#lsp#buffer_uri()
function! s:expand() abort
  let l:n = search('SOURCE U_ISP', 'nw')
  let l:pos = {'line': l:n - 1, 'character': 0}
  let l:r = cavim#lsp#rpc('textDocument/codeAction', {
        \ 'textDocument': {'uri': s:uri}, 'range': {'start': l:pos, 'end': l:pos},
        \ 'context': {'diagnostics': []}}, {'handleError': 0})
  for l:a in l:r.result
    if l:a.title =~# '^AutoInst:'
      return cavim#codeaction#execute(l:a, l:n, l:n)
    endif
  endfor
  return 0
endfunction

call TTrue(s:expand(), 'AutoInst applied')
let s:expanded = getline(1, '$')
let s:flat = substitute(join(s:expanded), '\s', '', 'g')
call TMatch(s:flat, '\V.cfg_mode({cfg[1:0],cfg[5:4]}),.cfg_en(1''b1),.out_valid(isp_valid),.out_ready(isp_ready),.out_data(isp_data),.out_last(isp_last),.unused()', 'manual expressions, group order, explicit open')
sleep 400m
call s:expand()
call TEqual(getline(1,'$'), s:expanded, 'AutoInst repeat stable')
call cursor(search('SOURCE U_ISP', 'nw'), 1)
let g:cavim.test_confirms = [0, 1]
call TEqual(cavim#codeaction#autowire(), 0, 'AutoWire cancel')
call TEqual(getline(1,'$'), s:expanded, 'cancel preserves manual mappings')
call TEqual(cavim#codeaction#autowire(), 1, 'AutoWire apply')
let s:wired = getline(1,'$')
call TMatch(join(s:wired), 'logic\s\+isp_valid;\s*logic\s\+isp_ready;\s*logic\s\+\[7:0\]\s\+isp_data;', 'reverse ready stays with producer')
sleep 400m
call cursor(search('SOURCE U_ISP', 'nw'), 1)
call TEqual(cavim#codeaction#autowire(), 0, 'no further declarations')
call TEqual(getline(1,'$'), s:wired, 'AutoWire repeat stable')

call TEqual(cavim#connect#wire_name('TOP.U_ISP', 'out_data', 'TOP.U_DMA', 'in_data'), 'isp_data', 'producer stream')
call TEqual(cavim#connect#wire_name('U_DMA', 'axi_mst_awvalid', 'U_MEM', 'axi_slv_awvalid'), 'axi_mst_awvalid', 'keep AXI field')
call TEqual(cavim#connect#base_name('LINKS.U_DMA', 'in_ready', 'LINKS.U_ISP', 'out_ready'), 'isp_ready',
      \ 'Connect names reverse ready after the producer')
" AutoInst already wired both ends to isp_ready: Connect recommends that net,
" so it finds the route done without asking anything.
let g:cavim.test_inputs = ['untouched']
let g:cavim.test_confirms = []
messages clear
Connect LINKS.U_DMA.in_ready LINKS.U_ISP.out_ready
call TMatch(execute('messages'), 'Connect: already connected that way; nothing to change', 'Connect reverses ready')
call TEqual(g:cavim.test_inputs, ['untouched'], 'Connect: no name asked')
call TEqual(getline(1,'$'), s:wired, 'Connect cancellation')
call cavim#interface#open('U_ISP', 'U_DMA')
let s:rows = b:cavim_interface.row_data
let s:names = map(copy(s:rows), 'v:val.inst1_port')
call TEqual(s:names[2:5], ['out_valid','out_ready','out_data','out_last'], 'Interface preserves first group')
let s:row = index(s:names, 'out_ready') + 4
call cursor(s:row, 1)
let g:cavim.test_inputs = ['']
normal C
normal C
call TEqual(g:cavim_last_input.default, 'isp_ready', 'Interface keeps existing reverse ready')
call TMatch(g:cavim_last_input.prompt, 'Wire name (U_ISP.out_ready - U_DMA.in_ready)', 'pair prompt')
call cavim#interface#close()
call TEqual(getline(1,'$'), s:wired, 'Interface cancellation')
silent write
sleep 400m
" U_ISP.out_last already drives isp_last: that net is the wire, not asked.
let g:cavim.test_inputs = ['untouched']
let g:cavim.test_confirms = [0, 1]
Connect LINKS.U_ISP.out_last LINKS.U_DMA.in_last
call TEqual(g:cavim_last_confirm, 'Apply Connect changes?', 'Connect reached preview')
call TMatch(join(g:cavim_last_confirm_preview), 'wire \S* isp_last at LINKS', 'Connect reuses isp_last')
call TEqual(getline(1,'$'), s:wired, 'decline connection')
Connect LINKS.U_ISP.out_last LINKS.U_DMA.in_last
let s:linked = getline(1,'$')
call TMatch(join(s:linked), '\.in_last\s*(isp_last)', 'complete missing stream link')
call TMatch(substitute(join(s:linked), '\s', '', 'g'), '\V.cfg_mode({cfg[1:0],cfg[5:4]}),.cfg_en(1''b1)', 'manual input mappings preserved')
sleep 400m
Connect LINKS.U_ISP.out_last LINKS.U_DMA.in_last
call TEqual(getline(1,'$'), s:linked, 'Connect repeat keeps one mapping')
call TEqual(g:cavim.test_inputs, ['untouched'], 'Connect: no name asked in three runs')
call TDone('test_generation_links')
