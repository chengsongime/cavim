" :Interface pair view — C (connect) and D (disconnect) flows, via the same
" entry points the buffer keys use, with scripted input().
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('interface_cd')
execute 'edit' s:dir . '/m_top.sv'
let s:src = bufnr('%')
call TTrue(TWaitForServer(), 'server ready')
sleep 400m

function! s:meta() abort
  return getbufvar(cavim#ui#find_buffer('CavimInterface'), 'cavim_interface', {})
endfunction

" 1-based row whose <side>_port is <port>, or 0.
function! s:row(side, port) abort
  let l:rows = get(s:meta(), 'row_data', [])
  for l:i in range(len(l:rows))
    if get(l:rows[l:i], a:side . '_port', '') ==# a:port
      return l:i + 1
    endif
  endfor
  return 0
endfunction

function! s:src_text() abort
  return join(getbufline(s:src, 1, '$'), "\n")
endfunction

call cavim#interface#open('u_src', 'u_dst')
let s:ib = cavim#ui#find_buffer('CavimInterface')
call TTrue(s:ib > 0, 'pair view open')
call TEqual(bufnr('%'), s:ib, 'focus on interface window')
call TTrue(s:row('inst1', 'o_b') > 0, 'row for o_b exists')
call TTrue(s:row('inst2', 'i_b') > 0, 'row for i_b exists')

" Mapped keys exist on the table buffer.
call TTrue(!empty(maparg('C', 'n')), 'C mapped in interface buffer')
call TTrue(!empty(maparg('D', 'n')), 'D mapped in interface buffer')

" --- C: invalid row is rejected, nothing changes ----------------------------
let s:before = s:src_text()
let g:cavim.test_inputs = ['99']
call cavim#interface#connect_from_view()
call TEqual(s:src_text(), s:before, 'invalid row: no edit')

" --- C: input->input is refused (both ports 'input') -------------------------
let g:cavim.test_inputs = [string(s:row('inst1', 'i_clk')), string(s:row('inst2', 'i_b')), 's_bad']
call cavim#interface#connect_from_view()
call TEqual(s:src_text(), s:before, 'input-to-input refused')

" --- C: connect u_src.o_b -> u_dst.i_b through new wire s_b ------------------
let g:cavim.test_inputs = [string(s:row('inst1', 'o_b')), string(s:row('inst2', 'i_b')), 's_b']
call cavim#interface#connect_from_view()
let s:t = s:src_text()
call TMatch(s:t, '\.o_b\s*(s_b)', 'u_src.o_b connected to s_b')
call TMatch(s:t, '\.i_b\s*(s_b)', 'u_dst.i_b connected to s_b')
call TMatch(s:t, 'logic \[7:0\] s_b;', 's_b declared with output port type')
call TEqual(len(filter(getbufline(s:src, 1, '$'), 'v:val =~# "\\<s_b;"')), 1, 's_b declared once')
" table refreshed in place
call TEqual(cavim#ui#find_buffer('CavimInterface'), s:ib, 'same table buffer reused')
let s:r = s:row('inst1', 'o_b')
call TEqual(get(get(s:meta().row_data, s:r - 1, {}), 'signal', ''), 's_b', 'table shows s_b on o_b row')
call TMatch(join(getbufline(s:ib, 1, '$'), "\n"), 'o_b\s*→.*s_b\s*→.*i_b', 'table row renders the new connection')

" --- D: disconnect the s_a connection ---------------------------------------
let s:ra = s:row('inst1', 'o_a')
call TEqual(get(get(s:meta().row_data, s:ra - 1, {}), 'signal', ''), 's_a', 'o_a row carries s_a')
let g:cavim.test_inputs = [string(s:ra)]
call cavim#interface#disconnect_from_view()
let s:t = s:src_text()
call TTrue(s:t !~# '\.o_a\s*(s_a)', 'u_src.o_a no longer on s_a')
call TTrue(s:t !~# '\.i_a\s*(s_a)', 'u_dst.i_a no longer on s_a')
call TNote('after D: ' . substitute(s:t, '\n', ' | ', 'g'))
let s:ra = s:row('inst1', 'o_a')
call TEqual(get(get(s:meta().row_data, s:ra - 1, {}), 'signal', 'x'), '', 'table shows o_a unconnected')

" --- D on a row without a connection warns and changes nothing ----------------
let s:before = s:src_text()
let g:cavim.test_inputs = [string(s:row('inst2', 'i_a'))]
messages clear
call cavim#interface#disconnect_from_view()
call TEqual(s:src_text(), s:before, 'D on unconnected row: no edit')
call TMatch(execute('messages'), 'row \d\+ has no connection', 'D on unconnected row: told')

" --- A port of the second instance alone on its net is shown connected --------
let s:rq = s:row('inst2', 'o_q')
call TEqual(get(get(s:meta().row_data, s:rq - 1, {}), 'signal', ''), 'o_q', 'o_q row carries the port of m_top')
let g:cavim.test_inputs = [string(s:rq)]
call cavim#config_set({'test_confirms': [0]})
call cavim#interface#disconnect_from_view()
call TMatch(g:cavim_last_confirm, 'o_q is still used.*output port of m_top', 'D on o_q: asked, the module port stays')
call TEqual(s:src_text(), s:before, 'D on o_q declined: no edit')

" --- edits are in the source buffer and the server sees them (re-query) -------
call cavim#interface#open('u_src', 'u_dst')
call TEqual(get(get(s:meta().row_data, s:row('inst1', 'o_b') - 1, {}), 'signal', ''), 's_b',
      \ 'fresh query after edits still sees s_b')

call TDone('test_interface_cd')
