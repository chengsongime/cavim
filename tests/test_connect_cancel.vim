" Cancelling :Connect at any step, or answering a step with
" nothing, says "Connect cancelled" once and changes no buffer or file.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('connect')
let s:files = filter(readdir(s:dir), 'v:val =~# "\\.sv$"')
let s:orig = {}
for s:f in s:files
  let s:orig[s:f] = readfile(s:dir . '/' . s:f)
endfor
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 600m

" The full answers (see test_connect.vim): selects source instance, its
" output, destination instance, its input (names are not asked); then
" replacing u_mid_b's i_data and the preview confirmation.
let s:selects = [0, 'o_data', 1, 'i_data']
let s:steps = [
      \ ['source instance', [-1], [], []],
      \ ['source port', [0, -1], [], []],
      \ ['destination instance', [0, 'o_data', -1], [], []],
      \ ['destination port', [0, 'o_data', 1, -1], [], []],
      \ ['new port name, then the menu', [0, 'o_data', 1, '+ New port', -1], [''], []],
      \ ['replacing a connected input', copy(s:selects), [], [0]],
      \ ['preview', copy(s:selects), [], [1, 0]],
      \ ]
for [s:name, s:sel, s:inp, s:conf] in s:steps
  call cavim#config_set({'test_selects': copy(s:sel), 'test_inputs': copy(s:inp),
        \ 'test_confirms': copy(s:conf)})
  messages clear
  call cavim#connect#start('m_leaf', 'm_leaf')
  let s:msgs = execute('messages')
  call TEqual(len(split(s:msgs, 'Connect cancelled', 1)) - 1, 1, s:name . ': "Connect cancelled" once')
  call TTrue(s:msgs !~# 'Connect: applied\|Error\|E\d\+:', s:name . ': no other outcome or error (' . s:msgs . ')')
  call TEqual([g:cavim.test_selects, g:cavim.test_inputs, g:cavim.test_confirms],
        \ [[], [], []], s:name . ': stopped at that step (all answers used)')
  call TFalse(&modified, s:name . ': buffer not modified')
  for s:f in s:files
    call TEqual(readfile(s:dir . '/' . s:f), s:orig[s:f], s:name . ': ' . s:f . ' unchanged on disk')
  endfor
endfor
call TEqual(getline(1, '$'), s:orig['m_top.sv'], 'top buffer unchanged after all of them')

call TDone('test_connect_cancel')
