" :Interface tables on interface ports: the types keep the interface name and
" the macros; C and D refuse such a port and say why, before anything is asked.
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
function! s:line(port) abort
  return getline(s:row('inst1', a:port) + 3)
endfunction
function! s:press(r, key) abort
  call cursor(a:r + 3, 1)
  execute 'normal' a:key
endfunction

call cavim#interface#open('u_src', 'u_dst')

call TMatch(s:line('lane_if'), 'm_bus_if.master \[`N_LANE\] lane_if .*m_bus_if \[`N_LANE\] \+lane_if', 'array: interface name, port and net')
call TMatch(s:line('mon_if'), 'm_bus_if.master \+mon_if \+| m_bus_if \+mon_if \+| m_bus_if.slave mon_if', 'one interface')
call TMatch(s:line('o_bus'), 'logic \[3:0\] \+o_bus \+→ wire \[`N_LANE-1:0\] \+bus', 'net type as written')

" ---- interface ports: refused, nothing asked, nothing written -------------------
let g:cavim.test_inputs = []
messages clear
call s:press(s:row('inst1', 'lane_if'), 'C')
call TEqual(get(b:, 'cavim_interface_pending', {}), {}, 'C: interface port not picked')
call TMatch(execute('1messages'), 'u_src\.lane_if is an interface port (m_bus_if\.master \[`N_LANE\]); C connects signals', 'C: why')
call s:press(s:row('inst1', 'o_busy'), 'C')
call s:press(s:row('inst2', 'one_if'), 'C')
call TMatch(execute('1messages'), 'u_dst\.one_if is an interface port (m_bus_if\.slave)', 'C on the second port: why')
call TEqual(cavim#interface#connect_row(bufnr('%'), s:row('inst1', 'o_busy'), s:row('inst2', 'one_if'), 'w'), 0, 'connect_row refuses')
let g:cavim.test_confirms = []
call s:press(s:row('inst1', 'mon_if'), 'D')
call TMatch(execute('1messages'), 'u_src\.mon_if is an interface port (m_bus_if\.master); it cannot be left open', 'D: why')
call TEqual(getbufline(s:src, 1, '$'), s:orig, 'source unchanged')

call TDone('test_interface_ports')
