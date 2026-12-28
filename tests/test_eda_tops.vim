" What a run says when its top is not the one of the project: VCS and Verdi
" without a top, a testbench as the top for SpyGlass, clocks of a design whose
" ports are asked for from the quickfix window.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden columns=200
let s:dir = resolve(TCopyFixture('eda_tops'))
let s:toml = s:dir . '/lazyverilog.toml'
let s:text = readfile(s:toml)
execute 'cd' fnameescape(s:dir)
call writefile(['#!/bin/sh', 'for a in "$@"; do [ "$prev" = "-l" ] && log="$a"; [ "$prev" = "-o" ] && out="$a"; prev="$a"; done',
      \ 'cp "$CV_LOG" "$log"', '[ "$CV_EXIT" = 0 ] && touch "$out"', 'exit $CV_EXIT'], s:dir . '/vcs.sh')
call writefile(['#!/bin/sh', 'd=$(dirname "$3")/cavim/consolidated_reports/t', 'mkdir -p "$d"',
      \ 'cp "$CV_LOG" "$d/moresimple.rpt"', 'cat "$CV_OUT"', 'exit $CV_EXIT'], s:dir . '/spyglass.sh')
call writefile(['#!/bin/sh', 'exec sleep 60'], s:dir . '/verdi.sh')
for s:tool in ['vcs', 'spyglass', 'verdi']
  call setfperm(s:dir . '/' . s:tool . '.sh', 'rwxr-xr-x')
endfor
call cavim#config_set({'test_confirms': [], 'eda': {'vcs': s:dir . '/vcs.sh', 'spyglass': s:dir . '/spyglass.sh',
      \ 'verdi': s:dir . '/verdi.sh', 'open_quickfix': 0}})
execute 'edit' s:dir . '/rtl/chip.sv'
call TTrue(TWaitForServer(), 'server runs')

function! s:run(command, log, status, ...) abort
  let [$CV_LOG, $CV_EXIT, $CV_OUT] = [a:log, a:status, a:0 ? a:1 : '/dev/null']
  execute a:command
  call cavim#eda#wait(a:command =~# '^Vcs' ? 'VCS' : 'SpyGlass', 20000)
  return cavim#eda#last_summary()
endfunction

" ---- VCS without a top ----------------------------------------------------------
let s:no_top = s:dir . '/logs/vcs_no_top.log'
let s:hint = 'no top given: top = "..." in [eda] of lazyverilog.toml'
let s:failed = 'VCS: 1 error(s), 0 warning(s), 0 info (exit 255)'
call TEqual(s:run('Vcs', s:no_top, 255), s:failed . '; ' . s:hint, 'an error in the elaboration')
VcsLog
call TEqual(cavim#eda#last_summary(), s:failed . '; ' . s:hint, ':VcsLog says the same')
call TEqual(s:run('Vcs -top tb_chip', s:no_top, 255), s:failed, 'a top in the arguments')
call TEqual(s:run('Vcs', TTestdata('eda_logs/vcs_error.log'), 255), s:failed, 'an error in the text has nothing to do with the top')
call TEqual(s:run('Vcs', TTestdata('eda_logs_failures/vcs_c_model.log'), 2), 'VCS: 2 error(s), 0 warning(s), 0 info (exit 2)', 'nor one in a C model')
call writefile(s:text + ['[eda]', 'top = "tb_chip"'], s:toml)
call TEqual(s:run('Vcs', s:no_top, 255), s:failed, 'with [eda] top')

" ---- a top in the arguments replaces the one of the project -----------------------
function! s:tops() abort
  let l:cmd = cavim#eda#job_info('VCS').cmd
  return filter(copy(l:cmd), 'v:key > 0 && l:cmd[v:key - 1] ==# "-top"')
endfunction
call TEqual(s:tops(), ['tb_chip'], '[eda] top')
let s:ok = 'VCS: 0 error(s), 0 warning(s), 0 info; '
let s:simv = 'simulate: :!.cache/lazyverilog/eda/vcs/simv'
call TEqual(s:run('Vcs -top tb_unit +define+X', '/dev/null', 0), s:ok . 'top tb_unit; ' . s:simv, 'and the result names it')
call TEqual([s:tops(), cavim#eda#job_info('VCS').cmd[-1]], [['tb_unit'], '+define+X'], 'only this one is elaborated')
call TEqual(json_decode(readfile(cavim#eda#job_info('VCS').run.dir . '/run.json')[0]).config.top, 'tb_unit', 'the record of the run')
VcsLog
call TEqual(cavim#eda#last_summary(), s:ok[:-3] . '; top tb_unit', ':VcsLog names it too')
call TEqual(s:run('Vcs -top tb_unit', s:no_top, 255), s:failed . '; top tb_unit', 'also when it failed')
call TEqual(s:run('Vcs -top tb_chip', '/dev/null', 0), s:ok . s:simv, 'the same top')
call TEqual(s:tops(), ['tb_chip'], 'given once')
call TEqual(s:run('Vcs -top tb_unit -top tb_chip', '/dev/null', 0), s:ok . 'top tb_unit tb_chip; ' . s:simv, 'several stay several')
call TEqual(s:tops(), ['tb_unit', 'tb_chip'], 'all of them')
call cavim#config_set({'eda': {'vcs_args': ['-sverilog', '-top', 'tb_chip']}})
call TEqual(s:run('Vcs -top tb_unit', '/dev/null', 0), s:ok . 'top tb_chip tb_unit; ' . s:simv, 'one in vcs_args stays, and is named')
call TEqual(s:tops(), ['tb_chip', 'tb_unit'], 'as VCS gets them')
call cavim#config_set({'eda': {'vcs_args': ['-sverilog']}})
call TEqual(s:run('Vcs', '/dev/null', 0), s:ok . s:simv, 'the next run has the one of the project again')
call TEqual(s:tops(), ['tb_chip'], 'which is not changed')
CvProjectSwitch unit
call s:run('Vcs', '/dev/null', 0)
call TEqual(s:tops(), ['tb_unit'], 'the top of a profile')
call TMatch(s:run('Vcs -top tb_chip', '/dev/null', 0), '^\V' . s:ok . 'top tb_chip; simulate', 'replaced')
call TEqual(s:tops(), ['tb_chip'], 'too')
execute 'CvProjectSwitch' '[design]'
call writefile(filter(copy(s:text), 'v:val !~# "^top"'), s:toml)
call TEqual(s:run('Vcs', s:no_top, 255), s:failed, 'no [design] top: the project has none to name')
call writefile(s:text, s:toml)

" ---- the simulation starts where VCS ran -------------------------------------------
let s:built = 'VCS: 0 error(s), 0 warning(s), 0 info; simulate: :!'
call TEqual(s:run('Vcs', '/dev/null', 0), s:built . '.cache/lazyverilog/eda/vcs/simv', 'without run_dir')
call writefile(insert(copy(s:text), 'run_dir = "sim/work"', 2), s:toml)
call TEqual(s:run('Vcs', '/dev/null', 0), s:built . 'cd sim/work && ../../.cache/lazyverilog/eda/vcs/simv', 'in run_dir')
let s:command = matchstr(cavim#eda#last_summary(), ':!\zs.*')
call setfperm(s:dir . '/.cache/lazyverilog/eda/vcs/simv', 'rwxr-xr-x')
call writefile(['#!/bin/sh', 'pwd'], s:dir . '/.cache/lazyverilog/eda/vcs/simv')
call TEqual(trim(system(s:command)), s:dir . '/sim/work', 'and the command runs there')
execute 'cd' fnameescape(s:dir . '/sim/work')
call TEqual(s:run('Vcs', '/dev/null', 0), s:built . '../../.cache/lazyverilog/eda/vcs/simv', 'Vim is there already')

" ---- from wherever Vim is -------------------------------------------------------------
" What the command prints: the directory it runs in.
function! s:runs_in() abort
  call writefile(['#!/bin/sh', 'pwd'], s:dir . '/.cache/lazyverilog/eda/vcs/simv')
  return trim(system(matchstr(cavim#eda#last_summary(), ':!\zs.*')))
endfunction
call TEqual(s:runs_in(), s:dir . '/sim/work', 'there')
for [s:from, s:command] in [['rtl', 'cd ../sim/work && ../../.cache/lazyverilog/eda/vcs/simv'], ['sim', 'cd work && ../../.cache/lazyverilog/eda/vcs/simv'],
      \ ['..', 'cd ' . fnamemodify(s:dir, ':t') . '/sim/work && ../../.cache/lazyverilog/eda/vcs/simv'],
      \ [TTestdata(), 'cd ' . s:dir . '/sim/work && ../../.cache/lazyverilog/eda/vcs/simv']]
  execute 'cd' fnameescape(s:from =~# '^/' ? s:from : s:dir . '/' . s:from)
  call TEqual([s:run('Vcs', '/dev/null', 0), s:runs_in()], [s:built . s:command, s:dir . '/sim/work'], 'from ' . s:from)
endfor
call writefile(s:text, s:toml)
execute 'cd' fnameescape(s:dir . '/rtl')
call TEqual([s:run('Vcs', '/dev/null', 0), s:runs_in()], [s:built . 'cd .. && .cache/lazyverilog/eda/vcs/simv', s:dir], 'without run_dir')
call mkdir(s:dir . '/a & b')
call writefile(insert(copy(s:text), 'run_dir = "a & b"', 2), s:toml)
call TEqual([s:run('Vcs', '/dev/null', 0), s:runs_in()], [s:built . "cd '../a & b' && ../.cache/lazyverilog/eda/vcs/simv", s:dir . '/a & b'], 'a name to quote')
" A run_dir that is a link: Vim is there although its name is another one.
call mkdir(s:dir . '/disk/run', 'p')
call system('ln -s disk/run ' . shellescape(s:dir . '/linked'))
call writefile(insert(copy(s:text), 'run_dir = "linked"', 2), s:toml)
execute 'cd' fnameescape(s:dir . '/linked')
call TEqual([s:run('Vcs', '/dev/null', 0), s:runs_in()], [s:built . '../../.cache/lazyverilog/eda/vcs/simv', s:dir . '/disk/run'], 'there through a link')
execute 'cd' fnameescape(s:dir)
call writefile(insert(copy(s:text), 'run_dir = "rtl"', 2), s:toml)
call cavim#config_set({'eda': {'workdir': s:dir . '/rtl/out'}})
call TEqual(s:run('Vcs', '/dev/null', 0), s:built . 'cd rtl && out/vcs/simv', 'the output below run_dir')
call cavim#config_set({'eda': {'workdir': ''}})
call writefile(s:text, s:toml)

" ---- the question about unsaved files names the top of the arguments ------------------
call append('$', '// unsaved')
for [s:command, s:top] in [['Vcs', '(the tool finds it)'], ['Vcs -debug_access -top tb_unit', 'tb_unit'], ['Verdi -top tb_unit', 'tb_unit']]
  let g:cavim.test_selects = [2]
  execute s:command
  call TMatch(join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n"), 'top       ' . s:top . '\n', s:command)
endfor
silent undo
set nomodified

" ---- Verdi without a top --------------------------------------------------------------------
Verdi
call TMatch(g:cavim_last_notify, '^\VVerdi: starting, ' . s:hint . ' (log ', 'Verdi says so too')
call cavim#verdi#close()
for s:i in range(100)
  if !cavim#verdi#running() | break | endif
  sleep 100m
endfor
Verdi -top tb_chip
call TMatch(g:cavim_last_notify, '^Verdi: starting (log ', 'with a top it does not')
call cavim#verdi#close()

" ---- SpyGlass stops at a syntax error ----------------------------------------------------------
let s:syntax = TTestdata('eda_logs_failures/syntax.rpt')
let s:stopped = 'SpyGlass: 2 error(s), 0 warning(s), 0 info (exit 6); stopped at a syntax error, the rules were not checked'
call TEqual(s:run('SpyGlass', s:syntax, 6, s:dir . '/logs/spyglass_stopped.stdout'), s:stopped, 'said in the summary')
let s:first = getqflist()[0]
call TMatch(s:first.text, '^SpyGlass stopped at a syntax error: no rule was checked\. .*testbench', 'and in the first entry')
call TEqual([fnamemodify(bufname(s:first.bufnr), ':t'), s:first.lnum, len(getqflist())], ['stdout.log', 4, 3], 'which leads to the output')
call setqflist([], 'f')
SpyGlassLog
call TEqual([cavim#eda#last_summary(), len(getqflist())], [s:stopped, 3], ':SpyGlassLog says the same')

" ---- both tops are testbenches ----------------------------------------------------------------------
CvProjectSwitch unit
let s:id = cavim#eda#job_info('SpyGlass').id
let g:cavim.test_confirms = [0]
SpyGlass
call TEqual(g:cavim_last_confirm, 'SpyGlass: select the design (:cvprojectswitch syn): tb_unit and tb_chip are testbenches. Run on tb_unit?',
      \ 'the profile with the design')
call TEqual(cavim#eda#job_info('SpyGlass').id, s:id, 'cancelled')
let g:cavim.test_confirms = [1]
call s:run('SpyGlass', s:syntax, 0)
call TTrue(index(readfile(cavim#eda#job_info('SpyGlass').cmd[3]), 'set_option top tb_unit') >= 0, 'run on it all the same')
call writefile(filter(copy(s:text), 'v:val !=# "top = \"chip\""'), s:toml)
let g:cavim.test_confirms = [0]
SpyGlass
call TMatch(g:cavim_last_confirm, '^SpyGlass: set a \[profile.NAME\] with the design on top: tb_unit and tb_chip are testbenches', 'no such profile')
call writefile(s:text, s:toml)

" ---- clocks: asked from the quickfix window ---------------------------------------------------------
CvProjectSwitch syn
for s:i in range(100)
  if has_key(get(cavim#width#query(cavim#lsp#buffer_uri(), ['chip']), 'chip', {}), 'ports') | break | endif
  sleep 100m
endfor
call cavim#ui#close_preview()
call cavim#qf#open()
call TEqual(&buftype, 'quickfix', 'setup: in the list')
let g:cavim.test_confirms = [1]
let s:id = cavim#eda#job_info('SpyGlass').id
SpyGlass cdc/cdc_verify_struct
call TEqual(g:cavim_last_confirm, 'No .sgdc names the clocks: draft this one?', 'the draft is offered')
call TEqual(cavim#eda#job_info('SpyGlass').id, s:id, 'and nothing run')
call TEqual(expand('%:t'), 'chip.sgdc', 'the draft is open')
call TEqual(map(filter(getline(1, '$'), 'v:val =~# "^\\(clock\\|reset\\)"'), 'split(v:val)[2]'),
      \ ['clk_i', 'ref_clk_i', 'jtag_tck_i', 'spi_sck_i', 'rst_ni', 'jtag_trst_ni'], 'JTAG and SPI clocks are clocks; tick_i is none')
let s:ports = map(['clk_i', 'jtag_tck_i'], '{"name": v:val, "direction": "input", "bits": 1}')
call TEqual(cavim#tb#clocks(s:ports).clocks, ['clk_i'], 'a testbench makes no clock for JTAG')

" ---- an unsaved .sgdc is one of the files of the run --------------------------------------------------
call append('$', 'clock -name tick_i -domain tick_i')
let g:cavim.test_selects = [2]
SpyGlass cdc/cdc_verify_struct
call TEqual(cavim#eda#last_precheck().unsaved, [s:dir . '/chip.sgdc'], 'asked before the run')
let g:cavim.test_selects = [0]
call s:run('SpyGlass cdc/cdc_verify_struct', s:syntax, 0)
call TEqual(readfile(s:dir . '/chip.sgdc')[-1], 'clock -name tick_i -domain tick_i', 'saved')
call TTrue(has_key(cavim#eda#job_info('SpyGlass').run.files, s:dir . '/chip.sgdc'), 'and recorded with the run')
call mkdir(s:dir . '/cdc')
call rename(s:dir . '/chip.sgdc', s:dir . '/cdc/own.sgdc')
bwipeout!
execute 'edit' s:dir . '/cdc/own.sgdc'
call setline(1, '# mine')
call cavim#config_set({'eda': {'spyglass_prj': ['read_file -type sgdc cdc/own.sgdc']}})
let g:cavim.test_selects = [2]
SpyGlass cdc/cdc_verify_struct
call TEqual(cavim#eda#last_precheck().unsaved, [s:dir . '/cdc/own.sgdc'], 'one named in eda.spyglass_prj too')
call cavim#config_set({'eda': {'spyglass_prj': []}})
set nomodified

" ---- the ports cannot be read ------------------------------------------------------------------------
call writefile(map(copy(s:text), 'substitute(v:val, ''"chip"'', ''"nowhere"'', "")'), s:toml)
let s:id = cavim#eda#job_info('SpyGlass').id
let g:cavim.test_confirms = [0]
SpyGlass cdc/cdc_verify_struct
call TEqual(g:cavim_last_confirm, 'SpyGlass: no .sgdc names the clocks, and the ports of nowhere cannot be read to draft one. Run without?', 'said, not run')
call TEqual(cavim#eda#job_info('SpyGlass').id, s:id, 'cancelled: no run')
let g:cavim.test_confirms = [1]
call s:run('SpyGlass cdc/cdc_verify_struct', s:syntax, 0)
call TTrue(cavim#eda#job_info('SpyGlass').id !=# s:id, 'run without clocks when asked to')
call TDone('test_eda_tops')
