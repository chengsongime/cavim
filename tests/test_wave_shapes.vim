" Waveform names of what real designs are full of (found on OpenTitan):
" signals in generate blocks, struct members, arrays of vectors, a filelist
" with a second top that is not simulated, state registers made of flop cells.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('wave_shapes')
function! s:open(file, pat) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  unlet! w:cavim_inst_path
  call cursor(1, 1)
  call TTrue(search(a:pat, 'c') > 0, 'found ' . a:pat)
endfunction
function! s:at() abort
  let l:t = cavim#wave#target('')
  return empty(l:t) ? [] : [l:t.scope, l:t.signal]
endfunction
function! s:error(arg) abort
  try
    return string(cavim#wave#target(a:arg))
  catch /^Wave:/
    return v:exception
  endtry
endfunction

call s:open('fifo.sv', 'storage;')
call TTrue(TWaitForServer(), 'ready')
for s:i in range(100)
  if get(cavim#index#get(cavim#lsp#buffer_uri(), ['FIFO']), 'complete', 0) | break | endif
  sleep 100m
endfor

" ---- which instances are offered ------------------------------------------------------
call cavim#config_set({'test_selects': [-1]})
call TEqual(s:at(), [], 'cancel')
call TEqual(g:cavim_last_select, ['CHIP.U_SINGLE', 'CHIP.gen_lane[0].U_FIFO', 'CHIP.gen_lane[1].U_FIFO'], 'only below [design].top')
call cavim#config_set({'test_selects': [-1], 'eda': {'wave_scope': {'ASPARE': '/tb2/u'}}})
call TEqual(s:at(), ['/tb2/u/U_FIFO/gen_multi', 'storage'], 'a mapped top says what is simulated')
call cavim#config_set({'eda': {'wave_scope': {'CHIP': '/tb/dut'}}})

" ---- generate blocks ---------------------------------------------------------------
call cavim#config_set({'test_selects': [2]})
call TEqual(s:at(), ['/tb/dut/gen_lane[1]/U_FIFO/gen_multi', 'storage'], 'declared in a generate block')
call cavim#instpath#remember(win_getid(), bufnr('%'), 'FIFO', 'CHIP.gen_lane[1].U_FIFO')
call search('dout = storage')
call search('storage')
call TEqual(s:at(), ['/tb/dut/gen_lane[1]/U_FIFO/gen_multi', 'storage[0]'], 'element of an array of vectors')
call TEqual(cavim#wave#target('storage[1][3:0]').signal, 'storage[1][3:0]', 'by name, selects of two dimensions')
call TEqual(cavim#wave#target('storage[1][3:0]').scope, '/tb/dut/gen_lane[1]/U_FIFO/gen_multi', 'by name, block found')
call TMatch(s:error('single'), "no signal 'single' in CHIP.gen_lane\\[1\\].U_FIFO", 'the branch this instance does not have')
let s:t = cavim#wave#target('CHIP.gen_lane[0].U_FIFO.gen_multi.wptr')
call TEqual([s:t.scope, s:t.signal, s:t.local], ['/tb/dut/gen_lane[0]/U_FIFO/gen_multi', 'wptr', 0], 'written path through the block')
call s:open('chip.sv', 'hit;')
call cavim#config_set({'test_selects': [1]})
call TEqual(s:at(), ['/tb/dut/gen_lane[1]', 'hit'], 'one of two iterations')
call TEqual(g:cavim_last_select, ['CHIP.gen_lane[0].hit', 'CHIP.gen_lane[1].hit'], 'iterations offered')
call TMatch(s:error('hit'), 'declared in 2 generate blocks', 'a bare name does not guess')

" ---- an array of instances -------------------------------------------------------------
call TEqual(cavim#wave#target('CHIP.U_BITS[1].q').scope, '/tb/dut/U_BITS[1]', 'written path to one of an array')
call s:open('cells.sv', 'q <= d')
call cavim#config_set({'test_selects': [1]})
call TEqual(s:at(), ['/tb/dut/U_BITS[1]', 'q'], 'picked from the array')
call TEqual(g:cavim_last_select, ['CHIP.U_BITS[0]', 'CHIP.U_BITS[1]', 'CHIP.U_CTRL.U_STATE.U_DFF'], 'each element offered')

" ---- struct members ----------------------------------------------------------------
call s:open('ctrl.sv', 'bus\.lane\[0\]\.valid')
call TEqual(s:at(), ['/tb/dut/U_CTRL', 'bus'], 'cursor on the struct')
call search('lane')
call TEqual(s:at(), ['/tb/dut/U_CTRL', 'bus.lane[0]'], 'cursor on a member')
call search('valid')
call TEqual(s:at(), ['/tb/dut/U_CTRL', 'bus.lane[0].valid'], 'cursor on the last member')
call TEqual(cavim#wave#target('bus.err').signal, 'bus.err', 'member by name')
call TEqual(cavim#wave#target('CHIP.U_CTRL.bus.lane[1].data[3]').signal, 'bus.lane[1].data[3]', 'member by full path')
call TMatch(s:error('CHIP.U_CTRL.bus.nosuch'), "no member 'nosuch' in bus", 'wrong member')
call TMatch(s:error('nosuch.err'), 'unknown or ambiguous RTL top', 'neither a top nor a signal')
call search('assign busy')
call TEqual(cavim#wave#plan('', line('.'), line('.')).pairs,
      \ [['/tb/dut/U_CTRL', 'busy'], ['/tb/dut/U_CTRL', 'state_q'], ['/tb/dut/U_CTRL', 'bus.lane[1].data[3]']], 'selection keeps members')

" ---- state register in a cell ----------------------------------------------------------
call TEqual(map(cavim#wave#fsm_plan('').pairs, 'v:val[1]'),
      \ ['clk', 'rst_n', 'state_q', 'state_d', 'bus'], 'machine found through STATE_REG and DFF')
call TEqual(v:errmsg, '', 'no Vim errors')
call TDone('test_wave_shapes')
