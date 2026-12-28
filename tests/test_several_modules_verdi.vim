" test_several_modules in a real FSDB: read the nWave list back.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
if !executable('verdi') || !executable('vcs') || empty($DISPLAY)
  call TNote('needs VCS, Verdi and X')
  call TDone('test_several_modules_verdi SKIPPED')
endif
let s:dir = TCopyFixture('several_modules')
let s:pli = $VERDI_HOME . '/share/PLI/VCS/LINUX64/'
call system('cd ' . shellescape(s:dir) . ' && vcs -full64 -sverilog -debug_access+all -P '
      \ . shellescape(s:pli . 'novas.tab') . ' ' . shellescape(s:pli . 'pli.a')
      \ . ' -f design.f tb.sv -top tb -o simv >build.log 2>&1 && ./simv >run.log 2>&1')
call TEqual(v:shell_error, 0, 'VCS FSDB generation ' . s:dir)
if v:shell_error
  call TDone('test_several_modules_verdi')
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
call s:open('all.sv', 'case (st)')
call TTrue(TWaitForServer(), 'LSP ready')
call TTrue(cavim#verdi#open('-ssf ' . s:dir . '/lanes.fsdb'), 'start Verdi with FSDB')
try
  call TTrue(cavim#verdi#wait(90000), 'connected')
  call cavim#config_set({'eda': {'wave_scope': {'CHIP': '/tb/dut'}}, 'test_selects': [1]})
  CvWaveFsm
  CvWaveGroup wr
  let s:l = '/tb/dut/gen_lane[1]/U_LANE/'
  call TEqual(s:shown(), map(['clk', 'rst_n', 'st[1:0]', 'go', 'done', 'wr_en', 'gen_buf[0]/wr_hit', 'gen_buf[1]/wr_hit'], 's:l . v:val'), 'exact nWave list')
finally
  VerdiClose
  for s:n in range(100)
    if !cavim#verdi#running()
      break
    endif
    sleep 150m
  endfor
endtry
call TDone('test_several_modules_verdi')
