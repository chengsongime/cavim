" On the Interface pair table, D disconnects the row under
" the cursor; C on one row then on another picks the two ports and asks only
" for the wire name (the driving port's name offered).  Esc drops a pick.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('interface_cd')
execute 'edit' s:dir . '/m_top.sv'
let s:src = bufnr('%')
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
function! s:src_text() abort
  return join(getbufline(s:src, 1, '$'), "\n")
endfunction
" Put the cursor on table row r and press key (the buffer mapping).
function! s:press(r, key) abort
  call cursor(a:r + 3, 1)
  execute 'normal' a:key
endfunction

call cavim#interface#open('u_src', 'u_dst')
let s:ib = cavim#ui#find_buffer('CavimInterface')
call TEqual(bufnr('%'), s:ib, 'focus on the table')
let g:cavim.test_inputs = []

" --- C, C: connect u_src.o_b -> u_dst.i_b -----------------------------------
call s:press(s:row('inst1', 'o_b'), 'C')
call TEqual(get(get(b:, 'cavim_interface_pending', {}), 'row', 0), s:row('inst1', 'o_b'), 'first C picks the row')
call TTrue(index(map(getmatches(), 'v:val.group'), 'CavimInterfacePick') >= 0, 'picked row highlighted')
call TMatch(execute('1messages'), 'u_src.o_b picked; press C on the u_dst', 'says what to do next')
let g:cavim.test_inputs = ['s_b']
call s:press(s:row('inst2', 'i_b'), 'C')
call TEqual(get(g:, 'cavim_last_input', {}).default, 'o_b', 'wire name offered: the driving port')
call TMatch(g:cavim_last_input.prompt, 'u_src\.o_b - u_dst\.i_b', 'prompt names both ports')
let s:t = s:src_text()
call TMatch(s:t, '\.o_b\s*(s_b)', 'u_src.o_b connected to s_b')
call TMatch(s:t, '\.i_b\s*(s_b)', 'u_dst.i_b connected to s_b')
call TEqual(get(b:, 'cavim_interface_pending', {}), {}, 'pick cleared after connecting')

" --- C, Esc: nothing ---------------------------------------------------------
let s:before = s:src_text()
call s:press(s:row('inst1', 'o_a'), 'C')
execute "normal \<Esc>"
call TEqual(get(b:, 'cavim_interface_pending', {}), {}, 'Esc drops the pick')
call TTrue(index(map(getmatches(), 'v:val.group'), 'CavimInterfacePick') < 0, 'highlight removed')
call TMatch(execute('1messages'), 'Connect cancelled', 'Esc: Connect cancelled')

" --- C, C, empty wire name: cancelled ----------------------------------------
let g:cavim.test_inputs = ['']
call s:press(s:row('inst1', 'o_b'), 'C')
call s:press(s:row('inst2', 'i_b'), 'C')
call TEqual(s:src_text(), s:before, 'empty wire name: no edit')
call TMatch(execute('1messages'), 'Connect cancelled', 'empty wire name: Connect cancelled')

" --- C on a row without an inst1 port: refused, no pick ----------------------
let s:only2 = s:row('inst2', 'o_q')
if s:meta().row_data[s:only2 - 1].inst1_port ==# ''
  call s:press(s:only2, 'C')
  call TEqual(get(b:, 'cavim_interface_pending', {}), {}, 'row without u_src port: no pick')
endif

" --- D on the cursor row -----------------------------------------------------
let s:ra = s:row('inst1', 'o_a')
call TEqual(get(s:meta().row_data[s:ra - 1], 'signal', ''), 's_a', 'o_a row carries s_a')
call s:press(s:ra, 'D')
let s:t = s:src_text()
call TTrue(s:t !~# '\.o_a\s*(s_a)', 'D: u_src.o_a no longer on s_a')
call TEqual(get(s:meta().row_data[s:row('inst1', 'o_a') - 1], 'signal', 'x'), '', 'D: table shows o_a unconnected')

" --- off the rows: the row-number prompts as before ---------------------------
call cursor(1, 1)
let g:cavim.test_inputs = [string(s:row('inst1', 'o_b'))]
normal D
call TTrue(s:src_text() !~# '\.o_b\s*(s_b)', 'D on the header: asks the row number')

call TDone('test_interface_rows')
