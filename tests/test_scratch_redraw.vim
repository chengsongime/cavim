" Re-rendering a scratch buffer (RtlTree forward/reverse/align, Interface
" table after connect and disconnect) must not raise W10 "Changing a
" readonly file", and must leave the buffer read-only, not modifiable and
" not modified.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" Run a:cmd, then check scratch buffer a:name: no W10 and its flags.
function! s:check(cmd, name, label) abort
  let v:warningmsg = ''
  silent! messages clear
  execute a:cmd
  let l:bnr = cavim#ui#find_buffer(a:name)
  call TTrue(l:bnr > 0, a:label . ': buffer exists')
  call TEqual(v:warningmsg . execute('messages') =~# 'W10', 0, a:label . ': no W10')
  call TEqual([getbufvar(l:bnr, '&readonly'), getbufvar(l:bnr, '&modifiable'), getbufvar(l:bnr, '&modified')],
        \ [1, 0, 0], a:label . ': read-only, not modifiable, not modified')
endfunction

" ---- RtlTree: forward, reverse, forward, align twice ---------------------------
let s:dir = TCopyFixture('rtltree')
execute 'edit' s:dir . '/m_top.sv'
let s:srcwin = win_getid()
call TTrue(TWaitForServer(), 'server ready')
sleep 600m
let s:tree = 'CavimRtlTree'
call s:check('call cavim#tree#open(0, 0)', s:tree, 'tree first render')
call win_gotoid(s:srcwin)
call s:check('call cavim#tree#open(1, 0)', s:tree, 'reverse tree')
call win_gotoid(s:srcwin)
call s:check('call cavim#tree#open(0, 0)', s:tree, 'forward again')
call win_gotoid(s:srcwin)
call s:check('call cavim#tree#open(0, 1)', s:tree, 'align')
call win_gotoid(s:srcwin)
call s:check('call cavim#tree#open(0, 1)', s:tree, 'align again')
call s:check('call cavim#tree#refresh()', s:tree, 'refresh')
only
silent! %bwipeout!

" ---- Interface: render, connect, disconnect ---------------------------------------
let s:dir = TCopyFixture('interface_cd')
execute 'edit' s:dir . '/m_top.sv'
sleep 400m

function! s:row(side, port) abort
  let l:rows = get(getbufvar(cavim#ui#find_buffer('CavimInterface'),
        \ 'cavim_interface', {}), 'row_data', [])
  for l:i in range(len(l:rows))
    if get(l:rows[l:i], a:side . '_port', '') ==# a:port
      return l:i + 1
    endif
  endfor
  return 0
endfunction

let s:if = 'CavimInterface'
call s:check("call cavim#interface#open('u_src', 'u_dst')", s:if, 'interface first render')
let g:cavim.test_inputs = [string(s:row('inst1', 'o_b')), string(s:row('inst2', 'i_b')), 's_b']
call s:check('call cavim#interface#connect_from_view()', s:if, 'after connect')
call TTrue(s:row('inst1', 'o_b') > 0, 'connect re-rendered the table')
let g:cavim.test_inputs = [string(s:row('inst1', 'o_a'))]
call s:check('call cavim#interface#disconnect_from_view()', s:if, 'after disconnect')
call s:check("call cavim#interface#open('u_src', 'u_dst')", s:if, 'interface reopened')

call TDone('test_scratch_redraw')
