" A module that cannot be elaborated and has nothing to do with the signal, as a
" library has them, does not stop :CvWave.  Where it is the hierarchy of the
" signal that has a gap, nothing is added without a question.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200
let s:dir = TCopyFixture('wave_library')
execute 'edit' fnameescape(s:dir . '/chip.sv')
call TTrue(TWaitForServer(), 'server ready')

function! s:target(signal, answers) abort
  let g:cavim.test_selects = a:answers
  unlet! g:cavim_last_select g:cavim_last_select_prompt
  call cursor(1, 1)
  call search('\C\<' . a:signal . '\>')
  try
    return cavim#wave#target('')
  catch /^Wave:/
    return v:exception
  endtry
endfunction

for s:i in range(150)
  let s:idx = cavim#instpath#index(cavim#lsp#buffer_uri(), 'counter')
  if !has_key(s:idx, 'error') && !s:idx.parsing && !empty(s:idx.not_elaborated) | break | endif
  sleep 100m
endfor
call TEqual(map(copy(s:idx.not_elaborated), 'matchstr(v:val.path, "^[^.]*")'), ['lib_arbiter'], 'setup: only the library module cannot be elaborated')
call TFalse(s:idx.complete, 'setup: the project as a whole is incomplete')

call TEqual(s:target('count_q', []), {'scope': '/tb_chip/u_chip/u_counter', 'signal': 'count_q', 'instance': 'tb_chip.u_chip.u_counter', 'local': 1},
      \ 'the only instance, without a question')
call TFalse(exists('g:cavim_last_select'), 'none asked')
call TEqual(cavim#wave#plan('', line('.'), line('.')).pairs, [['/tb_chip/u_chip/u_counter', 'count_q']], 'a selection')

call TEqual(get(s:target('seen_q', [1]), 'instance', ''), 'tb_unit.u_monitor', 'the one chosen')
call TEqual([g:cavim_last_select, g:cavim_last_select_prompt], [['tb_chip.u_monitor', 'tb_unit.u_monitor'], 'Add signal from which instance?'],
      \ 'several: the choice')
call TEqual(s:target('seen_q', [-1]), {}, 'cancelled')

" ---- a gap in the hierarchy of the signal ------------------------------------------
call TEqual(s:target('ring_q', [-1]), {}, 'asked for a single one too')
call TEqual([g:cavim_last_select, g:cavim_last_select_prompt], [['board.u_ring'],
      \ "Add signal from which instance? (there may be more: board.u_pad: module 'vendor_pad' not found)"], 'and why')
call TEqual(get(s:target('ring_q', [0]), 'scope', ''), '/board/u_ring', 'taken')
" Both tops are simulated: a gap in the one is a gap for a signal seen in the other.
call cavim#config_set({'eda': {'wave_scope': {'tb_chip': '/tb_chip', 'board': '/board'}}})
call TEqual(s:target('count_q', [-1]), {}, 'asked')
call TEqual([get(g:, 'cavim_last_select', []), get(g:, 'cavim_last_select_prompt', '')], [['tb_chip.u_chip.u_counter'],
      \ "Add signal from which instance? (there may be more: board.u_pad: module 'vendor_pad' not found)"], 'and why')
call cavim#config_set({'eda': {'wave_scope': {}}})
execute 'edit' fnameescape(s:dir . '/library.sv')
let s:said = s:target('node_q', [0])
call TMatch(string(s:said), '^''Wave: specify the full TOP\.instance\.signal: the hierarchy with lib_node is incomplete, lib_arbiter\>.*: \S', 'its own instances are not known: refused')
call TFalse(exists('g:cavim_last_select'), 'nothing offered')

" ---- answers of the server for now, or cut short: other tops may be missing -------
execute 'edit' fnameescape(s:dir . '/chip.sv')
for s:i in range(150)
  let s:answer = deepcopy(cavim#index#module(cavim#lsp#buffer_uri(), 'counter'))
  if !get(s:answer, 'parsing', 0) && !get(s:answer, 'indexing', 0) | break | endif
  sleep 100m
endfor
let s:answer.complete = 0
function! cavim#index#module(uri, module) abort
  return deepcopy(s:answer)
endfunction
let s:answer.unresolved = [{'path': 'board.u_pad', 'reason': "module 'vendor_pad' not found, the project is still being indexed"}]
call TEqual(s:target('count_q', [0]), 'Wave: try again soon, or specify the full TOP.instance.signal: the project is still being indexed', 'not read to the end')
let s:answer.unresolved = [{'path': 'board.u_ring', 'reason': 'stopped after 200000 instances'}]
call TEqual(s:target('count_q', [-1]), {}, 'asked')
call TEqual(get(g:, 'cavim_last_select_prompt', ''), 'Add signal from which instance? (there may be more: board.u_ring: stopped after 200000 instances)', 'the search stopped')
let s:answer.unresolved = [{'path': 'board.u_pad', 'reason': "module 'vendor_pad' not found"}]
call TEqual(get(s:target('count_q', []), 'instance', ''), 'tb_chip.u_chip.u_counter', 'a gap elsewhere: not asked')
call TDone('test_wave_library')
