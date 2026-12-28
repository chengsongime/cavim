" Verify the actual displayed list, not just the Tcl command's return code.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
if !executable('verdi') || !executable('vcs') || empty($DISPLAY)
  call TNote('needs VCS, Verdi and X')
  call TDone('test_wave_fsm_verdi SKIPPED')
endif
function! s:display(name) abort
  let l:list = s:dir . '/' . a:name . '.rc'
  call TEqual(cavim#verdi#send('wvSaveSignal -win [wvGetCurrentWindow -active] {' . l:list . '}').result, '1', 'save nWave list')
  let l:rows = filter(readfile(l:list), 'v:val =~# "^addSignal "')
  " nWave abbreviates successive entries in the same instance with -holdScope.
  let l:paths = []
  let l:scope = ''
  for l:row in l:rows
    let l:path = split(l:row)[-1]
    if l:row =~# ' -holdScope '
      let l:path = l:scope . l:path
    else
      let l:scope = matchstr(l:path, '^.*/')
    endif
    call add(l:paths, l:path)
  endfor
  return sort(l:paths)
endfunction
let s:dir = TCopyFixture('wave_fsm')
let s:pli = $VERDI_HOME . '/share/PLI/VCS/LINUX64/'
let s:cmd = 'cd ' . shellescape(s:dir) . ' && vcs -full64 -sverilog -P '
      \ . shellescape(s:pli . 'novas.tab') . ' ' . shellescape(s:pli . 'pli.a')
      \ . ' -f design.f tb.sv -top tb -o simv >build.log 2>&1 && ./simv >run.log 2>&1'
call system(s:cmd)
call TEqual(v:shell_error, 0, 'VCS FSDB generation ' . s:dir)
call TTrue(getfsize(s:dir . '/signals.fsdb') > 0, 'FSDB created')
execute 'edit' fnameescape(s:dir . '/dual.sv')
call TTrue(TWaitForServer(), 'LSP ready')
call search('case (wr_cur_st)')
let s:pos = getpos('.')
call TTrue(cavim#verdi#open('-ssf ' . s:dir . '/signals.fsdb'), 'start Verdi with FSDB')
try
  call TTrue(cavim#verdi#wait(60000), 'connected')
  call cavim#config_set({'eda': {'wave_scope': {'DUAL':'/tb/dut'}}, 'test_selects': [-1,1]})
  CvWaveFsm
  call TEqual(s:display('cancel'), [], 'cancel sends nothing')
  call feedkeys(":cvwavefsm\<CR>", 'xt')
  let s:wr = ['/tb/dut/wr_clk','/tb/dut/wr_rst_n','/tb/dut/wr_cur_st[1:0]',
        \ '/tb/dut/wr_nxt_st[1:0]','/tb/dut/wr_valid','/tb/dut/wr_ready']
  call TEqual(s:display('write'), sort(copy(s:wr)), 'only the selected write controller')
  CvWaveFsm count
  call TMatch(execute('messages'), 'no matching state machine', 'counter rejected')
  CvWaveFsm read_q
  let s:rd = ['/tb/dut/rd_clk','/tb/dut/rd_reset','/tb/dut/read_q[1:0]',
        \ '/tb/dut/read_d[1:0]','/tb/dut/rd_req','/tb/dut/rd_done']
  call TEqual(s:display('both'), sort(s:wr + s:rd), 'separate read controller, no duplicates or debug signals')
  call TEqual(getpos('.'), s:pos, 'cursor preserved')
finally
  VerdiClose
  for s:n in range(100)
    if !cavim#verdi#running()
      break
    endif
    sleep 150m
  endfor
endtry
call TDone('test_wave_fsm_verdi')
