" A file with several modules: the instance path, the waveform group and the
" state machine belong to the module the cursor is in, with generate block
" names and array indices.  The machine is one process: st <= NEXT directly.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('several_modules')
execute 'edit' fnameescape(s:dir . '/all.sv')
call TTrue(TWaitForServer(), 'ready')
for s:i in range(100)
  if get(cavim#index#get(cavim#lsp#buffer_uri(), ['CELL']), 'complete', 0) | break | endif
  sleep 100m
endfor
function! s:path(pat, picks) abort
  unlet! w:cavim_inst_path
  call cursor(1, 1)
  call TTrue(search(a:pat) > 0, 'found ' . a:pat)
  call setreg('"', '')
  let g:cavim_last_select = []
  call cavim#config_set({'test_selects': a:picks})
  messages clear
  CvPath
  return getreg('"')
endfunction

" ---- :cvpath --------------------------------------------------------------------------
call TEqual(s:path('^for (genvar i', []), 'CHIP', 'the top, first in the file')
call TEqual(s:path('case (st)', [1]), 'CHIP.gen_lane[1].U_LANE', 'second module, with its generate block')
call TEqual(g:cavim_last_select, ['CHIP.gen_lane[0].U_LANE', 'CHIP.gen_lane[1].U_LANE'], 'both instances offered')
CvPath
call TEqual(getreg('"'), 'CHIP.gen_lane[1].U_LANE', 'remembered: not asked again')
call TEqual(s:path('assign seen', [0]), 'CHIP.gen_lane[0].U_LANE.U_CELL', 'third module')
call TEqual(g:cavim_last_select, ['CHIP.gen_lane[0].U_LANE.U_CELL', 'CHIP.gen_lane[1].U_LANE.U_CELL'], 'not the one below SPARE')
call TEqual(s:path('^module UNUSED', []), 'UNUSED', 'instantiated nowhere: a top of its own')
call TMatch(execute('messages'), 'UNUSED is not used in CHIP', 'and says that it is not in the design')
execute 'edit' fnameescape(s:dir . '/spare.sv')
call TEqual(s:path('^module ONLY_HERE', []), 'SPARE.U_ONLY', 'only below another top')
call TMatch(execute('messages'), 'ONLY_HERE is not used in CHIP, only in SPARE', 'said so')

" ---- a favourite in the second module ----------------------------------------------------
execute 'edit' fnameescape(s:dir . '/all.sv')
call cavim#config_set({'favorites_dir': tempname()})
call s:path('^logic \[1:0\] st;', [0])
call search('\<st;')
CvFav
call TEqual(map(cavim#fav#load(s:dir), 'v:val.path . "." . v:val.signal'), ['CHIP.gen_lane[0].U_LANE.st'], 'favourite with the full path')

" ---- the group and the machine ------------------------------------------------------------
call cavim#config_set({'eda': {'wave_scope': {'CHIP': '/tb/dut'}}})
let s:l = '/tb/dut/gen_lane[0]/U_LANE'
call TEqual(cavim#wave#plan('wr', 0, 0).pairs, [[s:l, 'wr_en'], [s:l . '/gen_buf[0]', 'wr_hit'], [s:l . '/gen_buf[1]', 'wr_hit']], 'group with the generate blocks')
call TEqual(cavim#wave#fsm_plan('').pairs, map(['clk', 'rst_n', 'st', 'go', 'done'], '[s:l, v:val]'), 'one process: st, its clock, reset and conditions')
call TEqual(cavim#wave#fsm_plan('st').pairs[2], [s:l, 'st'], 'by name')
let s:error = ''
try
  call cavim#wave#fsm_plan('cnt')
catch /^Wave:/
  let s:error = v:exception
endtry
call TMatch(s:error, 'no matching state machine', 'the counter in the same process is none')
call TEqual(v:errmsg, '', 'no Vim errors')
call TDone('test_several_modules')
