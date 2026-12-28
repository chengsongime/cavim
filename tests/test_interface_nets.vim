" :Interface tables compare nets, not texts: x and x[0] of one bit are one
" net, bus[7:0] and bus[3:0] share bits, an element belongs to its array.
" D takes one side of a partial connection only.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('interface_nets')
execute 'edit' s:dir . '/m_top.sv'
let s:src = bufnr('%')
let s:win = win_getid()
let s:orig = getline(1, '$')
call TTrue(TWaitForServer(), 'server ready')
let s:start = reltime()
while !has_key(cavim#lsp#execute('lazyverilog.interface',
      \ [cavim#lsp#buffer_uri(), 'u_src', 'u_dst', 'm_top']).result, 'connections')
      \ && reltimefloat(reltime(s:start)) < 10
  sleep 50m
endwhile

function! s:meta() abort
  return getbufvar(cavim#ui#find_buffer('CavimInterface'), 'cavim_interface', {})
endfunction
function! s:row(side, port) abort
  let l:rows = get(s:meta(), 'row_data', [])
  for l:i in range(len(l:rows))
    if get(l:rows[l:i], a:side . '_port', '') ==# a:port
      return l:i + 1
    endif
  endfor
  return 0
endfunction
function! s:text() abort
  return join(getbufline(s:src, 1, '$'), "\n")
endfunction
function! s:line(port) abort
  return getline(s:row('inst1', a:port) + 3)
endfunction
function! s:press(r, key) abort
  call cursor(a:r + 3, 1)
  execute 'normal' a:key
endfunction

call cavim#interface#open('u_src', 'u_dst')

" ---- the pair table -----------------------------------------------------------
call TMatch(s:line('o_flag'), 'wire \[0:0\] \+flag = flag\[0\] .*i_flag', 'x and x[0]: one row')
call TMatch(s:line('o_bus'), 'wire \[`N_LANE-1:0\] \+bus = bus\[3:0\] .*i_bus', 'bus and bus[3:0]: one row, macro kept')
call TMatch(s:line('o_low'), 'big\[7:0\] \~ big\[3:0\] .*i_low', 'overlapping bits: marked')
call TTrue(s:row('inst1', 'o_far') != s:row('inst2', 'i_far'), 'separate bits stay two rows')
call TMatch(s:line('lane_if'),
      \ 'm_bus_if.master \[`N_LANE\] lane_if .*m_bus_if \[`N_LANE\] \+lane_if \~ lane_if\[1\] .*m_bus_if.slave \+one_if',
      \ 'array and element, with interface names')
call TMatch(join(getline(1, '$'), "\n"), 'x = y: one net, written in two ways   x \~ y: only a part in common', 'legend')

" ---- C on one net written in two ways: connected already -------------------------
let g:cavim.test_inputs = ['bus']
let g:cavim.test_confirms = []
call s:press(s:row('inst1', 'o_bus'), 'C')
call s:press(s:row('inst2', 'i_bus'), 'C')
call TMatch(execute('1messages'), 'connected already, nothing changed', 'C on one net')
call TEqual(getbufline(s:src, 1, '$'), s:orig, 'source unchanged')

let g:cavim.test_selects = [1]
call s:press(s:row('inst1', 'lane_if'), 'D')
call TMatch(execute('1messages'), 'u_dst\.one_if is an interface port (m_bus_if\.slave); it cannot be left open', 'D on an element')
call TEqual(getbufline(s:src, 1, '$'), s:orig, 'source unchanged')

" ---- D -----------------------------------------------------------------------------
let g:cavim.test_selects = [-1]
call s:press(s:row('inst1', 'o_low'), 'D')
call TEqual(g:cavim_last_select, ['u_src.o_low  (big[7:0])', 'u_dst.i_low  (big[3:0])'], 'partial: which side')
call TMatch(execute('1messages'), 'Disconnect cancelled', 'partial: cancelled')
call TEqual(getbufline(s:src, 1, '$'), s:orig, 'source unchanged')
let g:cavim.test_selects = [1]
call s:press(s:row('inst1', 'o_low'), 'D')
call TMatch(s:text(), '\.o_low   (big\[7:0\])', 'partial: the other side stays')
call TMatch(s:text(), '\.i_low  ()', 'partial: the picked side is open')
call s:press(s:row('inst1', 'o_flag'), 'D')
call TMatch(s:text(), '\.o_flag  ()', 'one net: first side')
call TMatch(s:text(), '\.i_flag ()', 'one net: second side')
call TTrue(s:text() !~# 'wire \[0:0\] flag;', 'one net: declaration gone with its last use')

" ---- the single table ----------------------------------------------------------------
call win_gotoid(s:win)
call cavim#interface#single('u_dst')
let s:t = join(getline(1, '$'), "\n")
call TMatch(s:t, 'i_bus \+← \+bus\[3:0\] = bus \+← u_src \+logic \[3:0\] \+o_bus', 'single: bus')
call TMatch(s:t, 'm_bus_if.slave one_if | \+lane_if\[1\] \~ lane_if | u_src m_bus_if.master \[`N_LANE\] lane_if', 'single: element and array')
call TMatch(s:t, 'x \~ y: only a part in common', 'single: legend')

call TDone('test_interface_nets')
