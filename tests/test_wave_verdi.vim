" Verify the actual displayed list, not just the Tcl command's return code.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
if !executable('verdi') || !executable('vcs') || empty($DISPLAY)
  call TNote('needs VCS, Verdi and X')
  call TDone('test_wave_verdi SKIPPED')
endif
let s:dir = TCopyFixture('wave')
let s:pli = $VERDI_HOME . '/share/PLI/VCS/LINUX64/'
let s:cmd = 'cd ' . shellescape(s:dir) . ' && vcs -full64 -sverilog -P '
      \ . shellescape(s:pli . 'novas.tab') . ' ' . shellescape(s:pli . 'pli.a')
      \ . ' -f design.f tb.sv -top tb -o simv >build.log 2>&1 && ./simv >run.log 2>&1'
call system(s:cmd)
call TEqual(v:shell_error, 0, 'VCS FSDB generation ' . s:dir)
call TTrue(getfsize(s:dir . '/signals.fsdb') > 0, 'FSDB created')
execute 'edit' fnameescape(s:dir . '/leaf.sv')
call TTrue(TWaitForServer(), 'LSP ready')
call search('flag')
let s:pos = getpos('.')
call TTrue(cavim#verdi#open('-ssf ' . s:dir . '/signals.fsdb'), 'start Verdi with FSDB')
try
  call TTrue(cavim#verdi#wait(60000), 'connected')
  call TFalse(cavim#wave#run('TOP.U_A.flag'), 'no implicit suffix matching')
  call TMatch(execute('messages'), 'scope /TOP/U_A missing', 'wrong testbench scope')
  call cavim#config_set({'eda': {'wave_scope': {'TOP':'/tb/dut'}}, 'test_selects': [-1,1]})
  call TFalse(cavim#wave#run(''), 'cancel picker')
  CvWave
  call TMatch(execute('messages'), 'added /tb/dut/U_B/flag in .*signals.fsdb', 'cursor and second instance')
  call TEqual(get(w:, 'cavim_inst_path', {}).path, 'TOP.U_B', 'remember success')
  call TFalse(cavim#wave#run('hidden'), 'known RTL net not dumped')
  call TMatch(execute('messages'), 'signal /tb/dut/U_B/hidden not visible', 'undumped message')
  call TTrue(cavim#wave#run('TOP.U_A.data'), 'full bus')
  call TFalse(cavim#wave#run('TOP.U_A.data[99]'), 'invalid bit')
  call TTrue(cavim#wave#run('TOP.lanes[2].U_LEAF.data[3]'), 'generated bit')
  call TEqual(getpos('.'), s:pos, 'cursor unchanged')
  let s:list = s:dir . '/display.rc'
  call TEqual(cavim#verdi#send('wvSaveSignal -win [wvGetCurrentWindow -active] {' . s:list . '}').result, '1', 'save nWave list')
  let s:rows = filter(readfile(s:list), 'v:val =~# "^addSignal "')
  call TEqual(len(s:rows), 3, 'only three successful adds')
  call TMatch(join(s:rows), '/tb/dut/U_A/data\[7:0\]', 'full bus displayed')
  call TMatch(join(s:rows), '/tb/dut/U_B/flag', 'correct sibling displayed')
  call TMatch(join(s:rows), '/tb/dut/lanes\[2\]/U_LEAF/data\[3\]', 'correct index displayed')
  call TEqual(cavim#verdi#send('wvCloseFile -win [wvGetCurrentWindow -active]').result, '1', 'close FSDB')
  call TFalse(cavim#wave#run('TOP.U_A.data'), 'no database')
  call TMatch(execute('messages'), 'no active waveform database', 'empty nWave message')
  execute 'edit' fnameescape(TCopyFixture('lint') . '/m_top.sv')
  call TFalse(cavim#wave#run('TOP.U_A.flag'), 'foreign project')
  call TMatch(execute('messages'), 'different Verdi project', 'foreign session message')
finally
  VerdiClose
  for s:n in range(100)
    if !cavim#verdi#running()
      break
    endif
    sleep 150m
  endfor
endtry
call TDone('test_wave_verdi')
