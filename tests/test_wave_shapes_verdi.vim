" The names of test_wave_shapes, in a real FSDB: read the nWave list back.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
if !executable('verdi') || !executable('vcs') || empty($DISPLAY)
  call TNote('needs VCS, Verdi and X')
  call TDone('test_wave_shapes_verdi SKIPPED')
endif
let s:dir = TCopyFixture('wave_shapes')
let s:pli = $VERDI_HOME . '/share/PLI/VCS/LINUX64/'
call system('cd ' . shellescape(s:dir) . ' && vcs -full64 -sverilog -debug_access+all -P '
      \ . shellescape(s:pli . 'novas.tab') . ' ' . shellescape(s:pli . 'pli.a')
      \ . ' -f design.f tb.sv -top tb -o simv >build.log 2>&1 && ./simv >run.log 2>&1 && ./simv +plain >>run.log 2>&1')
call TEqual(v:shell_error, 0, 'VCS FSDB generation ' . s:dir)
if v:shell_error
  call TDone('test_wave_shapes_verdi')
endif
" nWave abbreviates successive entries in the same scope with -holdScope.
function! s:shown() abort
  let l:list = tempname()
  call TEqual(cavim#verdi#send('wvSaveSignal -win [wvGetCurrentWindow -active] {' . l:list . '}').result, '1', 'save nWave list')
  let [l:paths, l:scope] = [[], '']
  for l:row in filter(readfile(l:list), 'v:val =~# "^addSignal "')
    let l:path = split(l:row)[-1]
    if l:row =~# ' -holdScope '
      let l:path = l:scope . l:path
    else
      let l:scope = matchstr(l:path, '^.*/')
    endif
    call add(l:paths, l:path)
  endfor
  return l:paths
endfunction
function! s:open(file, pat) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  unlet! w:cavim_inst_path
  call cursor(1, 1)
  call TTrue(search(a:pat, 'c') > 0, 'found ' . a:pat)
endfunction
call s:open('fifo.sv', 'storage;')
call TTrue(TWaitForServer(), 'LSP ready')
call TTrue(cavim#verdi#open('-ssf ' . s:dir . '/shapes.fsdb'), 'start Verdi with FSDB')
try
  call TTrue(cavim#verdi#wait(90000), 'connected')
  call cavim#config_set({'eda': {'wave_scope': {'CHIP': '/tb/dut'}}, 'test_selects': [2]})
  CvWave
  CvWave storage[1][3:0]
  call s:open('chip.sv', 'hit;')
  call cavim#config_set({'test_selects': [0]})
  CvWave
  call s:open('ctrl.sv', 'bus\.lane\[0\]\.valid')
  call search('valid')
  CvWave
  CvWave CHIP.U_BITS[1].q
  call cursor(1, 1)
  call search('assign busy')
  call feedkeys("V:cvwave\<CR>", 'xt')
  let s:l1 = '/tb/dut/gen_lane[1]/U_FIFO/gen_multi/'
  let s:want = [s:l1 . 'storage[1:0]', s:l1 . 'storage[1][3:0]', '/tb/dut/gen_lane[0]/hit',
        \ '/tb/dut/U_CTRL/bus.lane[0].valid', '/tb/dut/U_BITS[1]/q[0:0]', '/tb/dut/U_CTRL/busy', '/tb/dut/U_CTRL/state_q[1:0]',
        \ '/tb/dut/U_CTRL/bus.lane[1].data[3]']
  call TEqual(s:shown(), s:want, 'exact nWave list')
  CvWaveFsm
  call TEqual(s:shown()[len(s:want):], map(['clk', 'rst_n', 'state_q[1:0]', 'state_d[1:0]', 'bus'],
        \ '"/tb/dut/U_CTRL/" . v:val'), 'machine behind STATE_REG and DFF')
  " Another waveform in the same Verdi, relative to the project.  Without
  " "+struct" it has no structs, and the message says so.
  Verdi -ssf plain.fsdb
  call TMatch(cavim#verdi#send('wvGetActiveFileName -win [wvGetCurrentWindow -active]').result, 'plain.fsdb$', 'second waveform opened')
  messages clear
  Verdi -ssf nosuch.fsdb
  call TMatch(execute('messages'), 'cannot open .*nosuch.fsdb', 'missing waveform')
  messages clear
  CvWave bus.err
  call TMatch(execute('messages'), 'plain.fsdb.*+all', 'why the struct is missing')
finally
  VerdiClose
  for s:n in range(100)
    if !cavim#verdi#running()
      break
    endif
    sleep 150m
  endfor
endtry
call TDone('test_wave_shapes_verdi')
