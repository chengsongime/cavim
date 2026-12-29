" VCS runs that report nothing (no license; nothing changed) say why, and long
" paths leave room for the message.  Logs: testdata/eda_logs_vcs_silent.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:logs = TTestdata('eda_logs_vcs_silent')
let s:dir = TCopyFixture('eda_proj')
execute 'edit' s:dir . '/rtl/m_leaf.sv'
call writefile(['#!/bin/sh', 'prev=""', 'for a in "$@"; do [ "$prev" = "-l" ] && log="$a"; [ "$prev" = "-o" ] && out="$a"; prev="$a"; done',
      \ 'if [ -e "$out.daidir/.vcs.timestamp" ]; then echo old; else echo new; fi > "$out.seen"',
      \ 'mkdir -p "$out.daidir"; touch "$out.daidir/.vcs.timestamp"',
      \ 'cp "$CV_FAKE_LOG" "$log"', 'cat "$CV_FAKE_OUT"', 'exit $CV_FAKE_EXIT'], s:dir . '/vcs.sh')
call setfperm(s:dir . '/vcs.sh', 'rwxr-xr-x')
call cavim#config_set({'eda': {'vcs': s:dir . '/vcs.sh', 'open_quickfix': 1}})
function! s:run(log, out, status) abort
  let [$CV_FAKE_LOG, $CV_FAKE_OUT, $CV_FAKE_EXIT] = [a:log, a:out, a:status]
  Vcs
  call cavim#eda#wait('VCS', 20000)
  return cavim#eda#last_summary()
endfunction
function! s:shown() abort
  return getbufline(getqflist({'qfbufnr': 0}).qfbufnr, 1, '$')
endfunction

" ---- no license ------------------------------------------------------------------------
call TEqual(s:run(s:logs . '/no_license.log', s:logs . '/no_license.stdout', 255), 'VCS: 1 error(s), 0 warning(s), 0 info (exit 255)', 'one error')
let s:why = 'VCS got no license (exit 255): Cannot connect to the license server.'
call TEqual(s:shown()[0], 'stdout.log|20 error| ' . s:why, 'the reason comes first and can be read')
call TMatch(join(s:shown(), "\n"), 'Make sure that your SNPSLMD_LICENSE_FILE', 'with what VCS advises')
call TFalse(join(s:shown(), "\n") =~# 'sample for the tests\|not the log of a tool\|CPU time', 'without the banner')
cclose
call setqflist([], 'f')
VcsLog
call TEqual(getqflist()[0].text, s:why, ':VcsLog says the same')

" ---- nothing changed ---------------------------------------------------------------------
call TEqual(s:run(s:logs . '/unchanged.log', '/dev/null', 0), 'VCS: 0 error(s), 1 warning(s), 0 info', 'not silent')
call TMatch(s:shown()[0], '^vcs.log|\d\+ warning| VCS did not compile: nothing changed since its last run.*delete file \S\+/\.vcs\.timestamp and run VCS again\.$', 'says what to do')
call TEqual(readfile(cavim#eda#project().workdir . '/vcs/simv.seen'), ['new'], ':Vcs always compiles: the time stamp of the run before is gone')

" ---- built: how to start the simulation ----------------------------------------------------
call writefile(readfile(s:dir . '/vcs.sh')[:-2] + ['touch "$out"'] + readfile(s:dir . '/vcs.sh')[-1:], s:dir . '/vcs.sh')
execute 'cd' fnameescape(s:dir)
call TEqual(s:run('/dev/null', '/dev/null', 0), 'VCS: 0 error(s), 0 warning(s), 0 info; simulate: :!.cache/lazyverilog/eda/vcs/simv', 'the simulation')
call TEqual(s:run(s:logs . '/no_license.log', s:logs . '/no_license.stdout', 255), 'VCS: 1 error(s), 0 warning(s), 0 info (exit 255)', 'none after an error')

" ---- long paths ----------------------------------------------------------------------------
let s:deep = 'a_project_with_a_long_name/ip_with_a_long_name/rtl/verilog'
call writefile(['Lint-[UI] Unused input', s:deep . '/m_deep.sv, 5', '  Following is an unused input.', '  Source info: i_x', '',
      \ 'Error-[IND] Identifier not declared', 'rtl/m_top.sv, 7', "  Identifier 'q' has not been declared yet.", '',
      \ 'Error-[SFCOR] Source file cannot be opened', '  Source file "x.sv" cannot be opened.', ''], s:dir . '/deep.log')
execute 'cd' fnameescape(s:dir)
call s:run(s:dir . '/deep.log', '/dev/null', 255)
call TEqual(s:shown(), ["rtl/m_top.sv|7 error| [IND] Identifier not declared: Identifier 'q' has not been declared yet.",
      \ '|| [SFCOR] Source file cannot be opened: Source file "x.sv" cannot be opened.',
      \ '…/rtl/verilog/m_deep.sv|5 warning| [UI] Unused input: i_x'], 'the end of a long path, short ones whole')
call TEqual(fnamemodify(bufname(getqflist()[2].bufnr), ':p'), s:dir . '/' . s:deep . '/m_deep.sv', 'the entry keeps the whole path')
call TDone('test_eda_silent')
