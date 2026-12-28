" SpyGlass CDC and RDC goals: the clocks come from a .sgdc beside
" lazyverilog.toml; without one, one drafted from the top's ports is offered.
" Messages for the bits of one signal are one entry.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

call TEqual(cavim#eda#complete_goal('cdc/cdc_v', '', 0), ['cdc/cdc_verify_struct', 'cdc/cdc_verify'], 'goals complete')
call TEqual(cavim#eda#complete_goal('rdc_', '', 0), ['rdc/rdc_verify_struct'], 'without the part before the slash too')
call TEqual(getcompletion('SpyGlass lint/lint_rtl_', 'cmdline'), ['lint/lint_rtl_fast'], ':SpyGlass completes them')

let s:dir = TCopyFixture('eda_proj')
let s:toml = readfile(s:dir . '/lazyverilog.toml')
call writefile(insert(s:toml, 'top = "m_top"', index(s:toml, '[design]') + 1), s:dir . '/lazyverilog.toml')
let s:rpt = s:dir . '/moresimple.rpt'
let s:row = '%-9s%-20s%-12s%-12s%-20s%-8s%-6s%s'
let s:head = call('printf', [s:row, 'ID', 'Rule', 'Alias', 'Severity', 'File', 'Line', 'Wt', 'Message'])
let s:msgs = map(range(8), {_, i -> printf("Primary output signal 'o_data[%d]' is in the fan-out cone of clock 'm_top.i_clk' (at flop 'm_top.mem[0][%d]') and clock 'm_top.i_ck2' (at flop 'm_top.rd[0]')", i, i)})
let s:msgs += ["Primary output signal 'o_data[9]' is in the fan-out cone of clock 'm_top.i_clk' (at flop 'm_top.other[9]')",
      \ 'Signal a[1] drives b[2]', 'Signal a[2] drives b[1]', 'No index here']
call writefile([s:head] + map(copy(s:msgs), {i, m ->
      \ printf(s:row, printf('[%X]', i + 1), 'Clock_sync06', '', 'Error', 'rtl/m_top.sv', 7, 2, m)}), s:rpt)
call writefile(['#!/bin/sh', 'd=$(dirname "$3")/cavim/consolidated_reports/t', 'mkdir -p "$d"',
      \ 'cp ' . shellescape(s:rpt) . ' "$d/moresimple.rpt"', 'echo new > dashboard.log', 'echo new > goals_summary.log'], s:dir . '/spyglass.sh')
call setfperm(s:dir . '/spyglass.sh', 'rwxr-xr-x')
call cavim#config_set({'eda': {'spyglass': s:dir . '/spyglass.sh', 'open_quickfix': 0}})
execute 'edit' s:dir . '/rtl/m_top.sv'
call TTrue(TWaitForServer(), 'server runs')
let s:cwd = cavim#eda#cwd(cavim#eda#project())
call writefile(['mine'], s:cwd . '/goals_summary.log')
let s:sgdc = s:dir . '/m_top.sgdc'

" A lint goal asks for no clocks; a cdc goal does, and 'Run without' runs.
call cavim#eda#spyglass('lint/lint_rtl')
call TEqual(cavim#eda#wait('SpyGlass', 20000), 0, 'the lint goal runs without a question')
call TTrue(index(readfile(cavim#eda#job_info('SpyGlass').run.dir . '/cavim.prj'), 'set_option top m_top') >= 0,
      \ '[design].top is the top: no testbench above it')
let s:prj = readfile(cavim#eda#spyglass_project(cavim#eda#project(), 'cdc/cdc_verify'))
call TEqual(match(s:prj, 'mthresh'), -1, 'the limit for memories is for lint goals')
call TEqual(len(filter(copy(s:prj), 'v:val =~# "sgdc"')), 0, 'no .sgdc: none in the project file')

" The eight bits are one entry, others stay apart.
let s:list = map(getqflist(), 'v:val.text')
call TEqual(len(filter(copy(s:list), 'v:val =~# "Clock_sync06"')), 5, 'one entry for the bits of a signal')
call TTrue(index(map(copy(s:list), 'v:val =~# ''o_data\[0\.\.7\].*mem\[0\]\[0\.\.7\].*rd\[0\]'''), 1) >= 0, 'the range stands where the bit stood, other indices stay')
let s:merged = filter(getqflist(), 'v:val.text =~# "0\\.\\.7"')[0]
call TEqual(len(s:merged.user_data.cv_original), 8, 'the detail window has every original message')
call TEqual(len(filter(copy(s:list), 'v:val =~# "Signal a"')), 2, 'two indices that change differently are not merged')

let g:cavim.test_confirms = [2]
call cavim#eda#spyglass('cdc/cdc_verify_struct')
call TEqual(cavim#eda#wait('SpyGlass', 20000), 0, 'Run without: the goal runs')
call TFalse(filereadable(s:sgdc), 'and nothing is written')

let s:id = cavim#eda#job_info('SpyGlass').id
let g:cavim.test_confirms = [0]
call cavim#eda#spyglass('cdc/cdc_verify_struct')
call TEqual([cavim#eda#job_info('SpyGlass').id, filereadable(s:sgdc)], [s:id, 0], 'cancelled: no run, no file')

let g:cavim.test_confirms = [1]
call cavim#eda#spyglass('cdc/cdc_verify_struct')
call TEqual(cavim#eda#job_info('SpyGlass').id, s:id, 'drafted: not run yet')
call TEqual(expand('%:p'), s:sgdc, 'the draft is opened')
call TEqual(filter(getline(1, '$'), 'v:val =~# "^[a-z]"'), ['current_design m_top',
      \ 'clock -name i_clk -domain i_clk', 'reset -name i_rst_n -value 0'], 'clocks and resets of the top')
close

" It is read from then on, and nothing is asked.
let g:cavim.test_confirms = []
call cavim#eda#spyglass('cdc/cdc_verify_struct')
call TEqual(cavim#eda#wait('SpyGlass', 20000), 0, 'with the .sgdc the goal runs without a question')
let s:prj = readfile(cavim#eda#spyglass_project(cavim#eda#project(), 'cdc/cdc_verify'))
call TEqual(s:prj[-2 :], ['read_file -type sgdc ' . s:sgdc, 'current_goal cdc/cdc_verify'], '.sgdc before the goal')
call cavim#config_set({'eda': {'spyglass_prj': ['read_file -type sgdc /my/own.sgdc']}})
let s:prj = readfile(cavim#eda#spyglass_project(cavim#eda#project(), 'cdc/cdc_verify'))
call TEqual(filter(s:prj, 'v:val =~# "sgdc"'), ['read_file -type sgdc /my/own.sgdc'], 'one named in eda.spyglass_prj is the only one')

" What SpyGlass writes into the project's directory goes with the run; a file that was there stays.
call TEqual([filereadable(s:cwd . '/dashboard.log'), readfile(s:cwd . '/goals_summary.log')], [0, ['new']], 'no new file in the project')
call TTrue(!empty(glob(s:dir . '/.cache/lazyverilog/eda/spyglass/runs/*/dashboard.log')), 'it is with the run')
call TDone()
