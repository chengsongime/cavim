" Verify the actual displayed list, not just the Tcl command's return code.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
if !executable('verdi') || !executable('vcs') || empty($DISPLAY)
  call TNote('needs VCS, Verdi and X')
  call TDone('test_wave_batch_verdi SKIPPED')
endif
let s:dir = TCopyFixture('wave_batch')
let s:pli = $VERDI_HOME . '/share/PLI/VCS/LINUX64/'
let s:cmd = 'cd ' . shellescape(s:dir) . ' && vcs -full64 -sverilog -P '
      \ . shellescape(s:pli . 'novas.tab') . ' ' . shellescape(s:pli . 'pli.a')
      \ . ' -f design.f tb.sv -top tb -o simv >build.log 2>&1 && ./simv >run.log 2>&1'
call system(s:cmd)
call TEqual(v:shell_error, 0, 'VCS FSDB generation ' . s:dir)
call TTrue(getfsize(s:dir . '/signals.fsdb') > 0, 'FSDB created')
execute 'edit' fnameescape(s:dir . '/leaf.sv')
call TTrue(TWaitForServer(), 'LSP ready')
call search('wire fire')
let s:pos = getpos('.')
call TTrue(cavim#verdi#open('-ssf ' . s:dir . '/signals.fsdb'), 'start Verdi with FSDB')
try
  call TTrue(cavim#verdi#wait(60000), 'connected')
  call cavim#config_set({'eda': {'wave_scope': {'TOP':'/tb/dut'}}, 'test_selects': [0]})
  CvWaveGroup wr
  call TMatch(bufname(), 'CavimWaveReport', 'batch report')
  call TMatch(getline(1), '3 added, 1 failed', 'partial success')
  call TMatch(join(getline(1,'$')), '/tb/dut/U_A/wr_hidden  not visible', 'undumped member')
  normal q
  call TEqual(getpos('.'), s:pos, 'close returns to source')
  call TEqual(w:cavim_inst_path.path, 'TOP.U_A', 'remember local batch')
  CvWaveGroup absent
  call TMatch(execute('messages'), 'no signals found for absent_', 'empty group')
  execute 'edit' fnameescape(s:dir . '/top.sv')
  call search('U_A\.fire')
  call feedkeys("v$:cvwave\<CR>", 'xt')
  call TMatch(execute('messages'), '2 added, 0 failed', 'visual expression')
  let s:list = s:dir . '/display.rc'
  call TEqual(cavim#verdi#send('wvSaveSignal -win [wvGetCurrentWindow -active] {' . s:list . '}').result, '1', 'save nWave list')
  let s:rows = filter(readfile(s:list), 'v:val =~# "^addSignal "')
  call TEqual(len(s:rows), 5, 'three dumped members and two distinct references')
  " nWave abbreviates successive entries in the same instance with -holdScope.
  let s:paths = []
  let s:scope = ''
  for s:row in s:rows
    let s:path = split(s:row)[-1]
    if s:row =~# ' -holdScope '
      let s:path = s:scope . s:path
    else
      let s:scope = matchstr(s:path, '^.*/')
    endif
    call add(s:paths, s:path)
  endfor
  call TEqual(sort(s:paths), ['/tb/dut/U_A/fire','/tb/dut/U_A/wr_data[7:0]',
        \ '/tb/dut/U_A/wr_ready','/tb/dut/U_A/wr_valid','/tb/dut/U_B/fire'], 'exact display list')
finally
  VerdiClose
  for s:n in range(100)
    if !cavim#verdi#running()
      break
    endif
    sleep 150m
  endfor
endtry
call TDone('test_wave_batch_verdi')
