" Every VCS / SpyGlass start has its own run directory:
" run.json with time, configuration, command, file versions and exit
" status; a run that writes no log shows its own output, never an older
" run's errors; a start that fails replaces the old list; the answer of a
" run replaced by a newer one (stop, restart) is not shown.  Stand-in
" tools pick their behaviour from $CV_FAKE.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('eda_proj')
let s:logs = g:cv_root . '/testdata/eda_logs'
let s:fake = s:dir . '/fake-vcs.sh'
call writefile([
      \ '#!/bin/sh',
      \ 'log=""; prev=""',
      \ 'for a in "$@"; do [ "$prev" = "-l" ] && log="$a"; prev="$a"; done',
      \ 'case "$CV_FAKE" in',
      \ '  error) cp ' . shellescape(s:logs . '/vcs_error.log') . ' "$log"; exit 1;;',
      \ '  clean) : > "$log"; echo "V C S   S i m u l a t i o n"; exit 0;;',
      \ '  nolog) echo "Error: license checkout failed for VCSCompiler_Net"; exit 2;;',
      \ '  silent) exit 2;;',
      \ '  slow) sleep 3; cp ' . shellescape(s:logs . '/vcs_error.log') . ' "$log"; exit 1;;',
      \ 'esac'], s:fake)
call setfperm(s:fake, 'rwxr-xr-x')
let s:fake_sg = s:dir . '/fake-spyglass.sh'
call writefile(['#!/bin/sh', 'echo "SpyGlass: goal setup failed"', 'exit 2'], s:fake_sg)
call setfperm(s:fake_sg, 'rwxr-xr-x')
call cavim#config_set({'eda': {'vcs': s:fake, 'spyglass': s:fake_sg, 'open_quickfix': 0}})
execute 'edit' s:dir . '/rtl/m_leaf.sv'

function! s:vcs(mode) abort
  let $CV_FAKE = a:mode
  call cavim#eda#vcs('')
  return cavim#eda#wait('VCS', 20000)
endfunction

function! s:qf() abort
  return getqflist({'title': 1, 'items': 1})
endfunction

function! s:meta(ctx) abort
  return json_decode(join(readfile(a:ctx.run.dir . '/run.json'), ''))
endfunction

" ---- an error run: own directory and record ----------------------------------
call TEqual(s:vcs('error'), 1, 'error run exits 1')
let s:r1 = cavim#eda#job_info('VCS')
call TMatch(s:r1.run.dir, '/\.cache/lazyverilog/eda/vcs/runs/\d\{8}-\d\{6}-\d\+-\d\+$', 'run directory per start')
call TEqual(s:r1.vcs_log, s:r1.run.dir . '/vcs.log', 'vcs -l log in the run directory')
call TEqual(s:qf().title, 'VCS run ' . s:r1.id, 'quickfix title names the run')
call TEqual(map(s:qf().items, 'v:val.type'), ['E'], 'the error is listed')
let s:m = s:meta(s:r1)
call TEqual([s:m.id, s:m.tool, s:m.status, s:m.state], [s:r1.id, 'VCS', 1, 'finished'], 'run.json: id, tool, status')
call TEqual(s:m.cmd, s:r1.cmd, 'run.json: command')
call TEqual(s:m.config.filelist, s:dir . '/rtl/design.f', 'run.json: filelist')
call TEqual(s:m.config.defines, ['SYNTHESIS', 'WIDTH=8'], 'run.json: defines')
call TEqual(get(get(s:m.files, s:dir . '/rtl/m_leaf.sv', {}), 'sha256', ''),
      \ sha256(join(readfile(s:dir . '/rtl/m_leaf.sv', 'b'), "\n")), 'run.json: file versions')
call TTrue(s:m.start =~# '^\d\{4}-\d\d-\d\d \d\d:\d\d:\d\d$' && !empty(s:m.end), 'run.json: start and end times')

" ---- a run that writes no log: its own output, not the old error --------------
call TEqual(s:vcs('nolog'), 2, 'no-log run exits 2')
let s:r2 = cavim#eda#job_info('VCS')
call TTrue(s:r2.id !=# s:r1.id && s:r2.run.dir !=# s:r1.run.dir, 'a new run directory')
let s:items = s:qf().items
call TEqual(s:qf().title, 'VCS run ' . s:r2.id, 'list is the new run')
call TMatch(get(get(s:items, 0, {}), 'text', ''), 'VCS run ' . s:r2.id . ' exited 2 without a log; its output:',
      \ 'says the run wrote no log')
call TMatch(get(get(s:items, 1, {}), 'text', ''), 'license checkout failed', "shows this run's output")
call TEqual(len(filter(copy(s:items), 'v:val.text =~# "IND\\|undeclared"')), 0, 'the old error is not shown')
call TEqual(len(s:items), 2, 'nothing else')

call TEqual(s:vcs('silent'), 2, 'silent run exits 2')
call TMatch(get(get(s:qf().items, 0, {}), 'text', ''), 'exited 2 without a log and printed nothing', 'silent run said so')
call TEqual(len(s:qf().items), 1, 'silent run: one line')

" ---- :VcsLog loads the last run's log -----------------------------------------
call TEqual(s:vcs('error'), 1, 'error again')
cexpr []
VcsLog
call TEqual(len(getqflist()), 1, ':VcsLog reads the last run')

" ---- a start that fails replaces the list ---------------------------------------
call cavim#config_set({'eda': {'vcs': s:dir . '/no-such-vcs'}})
messages clear
call TEqual(s:vcs('error'), -1, 'failed start: status -1')
let s:r3 = cavim#eda#job_info('VCS')
call TEqual(s:r3.state, 'not started', 'failed start recorded')
call TEqual(map(s:qf().items, 'v:val.text'), ['VCS run ' . s:r3.id . ' not started: ' . s:dir
      \ . '/no-such-vcs not found in PATH (source the EDA setup before starting gvim)'],
      \ 'list says the run did not start; no old error')
call TEqual(s:meta(s:r3).state, 'not started', 'run.json of the failed start')
call cavim#config_set({'eda': {'vcs': s:fake}})

" ---- stop and restart: the stopped run's answer is not shown --------------------
let $CV_FAKE = 'slow'
call cavim#eda#vcs('')
let s:slow = cavim#eda#job_info('VCS')
call TTrue(cavim#eda#running('VCS'), 'slow run started')
call cavim#eda#stop('VCS')
let $CV_FAKE = 'clean'
call cavim#eda#vcs('')
let s:fast = cavim#eda#job_info('VCS')
call TTrue(s:fast isnot s:slow, 'restart is a new run')
call TEqual(cavim#eda#wait('VCS', 20000), 0, 'restart finished')
sleep 3500m
call TEqual(s:qf().title, 'VCS run ' . s:fast.id, 'list stays on the new run')
call TEqual(s:qf().items, [], 'no stale error from the stopped run')
call TEqual(get(s:slow, 'state', ''), 'superseded', 'stopped run marked superseded')
call TEqual(s:meta(s:slow).state, 'superseded', 'its run.json says so')

" ---- stop without restarting: the list says the run was stopped --------------------
let $CV_FAKE = 'slow'
call cavim#eda#vcs('')
let s:stopped = cavim#eda#job_info('VCS')
call cavim#eda#stop('VCS')
call TEqual(cavim#eda#wait('VCS', 20000) != 0, 1, 'stopped run ended')
call TEqual(map(s:qf().items, 'v:val.text'), ['VCS run ' . s:stopped.id . ' stopped (:CvStop); output: '
      \ . s:stopped.log], 'list says it was stopped, no error parsed')
call TEqual(s:meta(s:stopped).state, 'stopped', 'run.json: stopped')

" ---- SpyGlass without a report: an older report is never read --------------------
let s:old = s:dir . '/.cache/lazyverilog/eda/spyglass/cavim/lint/lint_rtl/spyglass_reports'
call mkdir(s:old, 'p')
call writefile(readfile(s:logs . '/moresimple.rpt'), s:old . '/moresimple.rpt')
call cavim#eda#spyglass('')
call TEqual(cavim#eda#wait('SpyGlass', 20000), 2, 'SpyGlass stand-in exits 2')
let s:sg = cavim#eda#job_info('SpyGlass')
call TEqual(s:qf().title, 'SpyGlass run ' . s:sg.id, 'list is this SpyGlass run')
call TMatch(get(get(s:qf().items, 0, {}), 'text', ''), 'exited 2 without a moresimple.rpt; its output:', 'no report said')
call TMatch(get(get(s:qf().items, 1, {}), 'text', ''), 'goal setup failed', 'its output shown')
call TEqual(len(s:qf().items), 2, 'old report not read')
call TMatch(readfile(s:sg.run.dir . '/cavim.prj')[3], '^set_option projectwdir ' . s:sg.run.dir . '$',
      \ 'SpyGlass works in the run directory')

call TDone('test_eda_runs')
