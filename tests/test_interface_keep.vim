" :Interface pair view keeps what is already wired:
" C onto a driven output reads its signal and asks before replacing the
" input's constant; D lists what still uses the signal, asks, and keeps it
" declared.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('interface_keep')
execute 'edit' s:dir . '/m_top.sv'
let s:src = bufnr('%')
let s:orig = getline(1, '$')
call TTrue(TWaitForServer(), 'server ready')
sleep 400m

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

function! s:src_lines() abort
  return getbufline(s:src, 1, '$')
endfunction

call cavim#interface#open('u_src', 'u_dst')
let s:ib = cavim#ui#find_buffer('CavimInterface')
call TTrue(s:ib > 0, 'pair view open')
let s:r1 = s:row('inst1', 'o_a')
let s:r2 = s:row('inst2', 'i_a')
call TTrue(s:r1 > 0 && s:r2 > 0, 'rows for o_a and i_a')

" ---- C, declined: i_a keeps 4'd0, nothing changes ------------------------------
call cavim#config_set({'test_inputs': [string(s:r1), string(s:r2), 's_new'],
      \ 'test_confirms': [0]})
messages clear
call cavim#interface#connect_from_view()
call TEqual(g:cavim.test_confirms, [], 'decline: replacement asked')
call TMatch(get(g:, 'cavim_last_confirm', ''), "u_dst\\.i_a: 4'd0 -> s_a",
      \ 'decline: old and new value shown, the new one is the existing net')
call TMatch(execute('messages'), 'Connect cancelled: existing connections kept', 'decline: told')
call TEqual(s:src_lines(), s:orig, 'decline: source unchanged')

" ---- C, accepted: i_a reads s_a; o_a and the assign keep it; no s_new -----------
call cavim#config_set({'test_inputs': [string(s:r1), string(s:r2), 's_new'],
      \ 'test_confirms': [1]})
messages clear
call cavim#interface#connect_from_view()
let s:t = join(s:src_lines(), "\n")
call TMatch(s:t, '\.o_a\s*(s_a)', 'u_src.o_a keeps s_a')
call TMatch(s:t, '\.i_a\s*(s_a)', 'u_dst.i_a reads s_a')
call TMatch(s:t, 'assign o_x = s_a;', 'the existing load is untouched')
call TTrue(s:t !~# 's_new', 'no second net')
call TMatch(execute('messages'), 'Connect: keeps u_src\.o_a(s_a)', 'kept connection reported')

" ---- D, declined: the assign still reads s_a; listed; nothing changes -----------
let s:before = s:src_lines()
call cavim#config_set({'test_inputs': [string(s:row('inst1', 'o_a'))], 'test_confirms': [0]})
messages clear
call cavim#interface#disconnect_from_view()
call TEqual(g:cavim.test_confirms, [], 'D decline: asked')
call TMatch(get(g:, 'cavim_last_confirm', ''), 's_a is still used.*line \d\+: assign o_x = s_a;',
      \ 'D decline: remaining load listed')
call TMatch(execute('messages'), 'Disconnect cancelled, nothing changed', 'D decline: told')
call TEqual(s:src_lines(), s:before, 'D decline: source unchanged')

" ---- D, accepted: ports disconnected, s_a stays declared for the assign ---------
call cavim#config_set({'test_inputs': [string(s:row('inst1', 'o_a'))], 'test_confirms': [1]})
call cavim#interface#disconnect_from_view()
let s:t = join(s:src_lines(), "\n")
call TTrue(s:t !~# '\.o_a\s*(s_a)', 'u_src.o_a disconnected')
call TTrue(s:t !~# '\.i_a\s*(s_a)', 'u_dst.i_a disconnected')
call TMatch(s:t, 'logic \[3:0\] s_a;', 's_a still declared')
call TMatch(s:t, 'assign o_x = s_a;', 'assign kept')

call TDone('test_interface_keep')
