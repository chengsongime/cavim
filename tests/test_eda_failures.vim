" Runs that fail: every message of the report, its severity, the exit status,
" what the C compiler says, the names of missing modules, and results that
" arrive while a popup has the focus.  Logs: testdata/eda_logs_failures.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:logs = TTestdata('eda_logs_failures')

" ---- SpyGlass ---------------------------------------------------------------
let s:hex = readfile(s:logs . '/hex_ids.rpt')
let s:it = cavim#eda#parse_moresimple(s:hex, '/w')
call TEqual(map(copy(s:it), 'v:val.type . matchstr(v:val.text, "^\\S*")'), ['I[DetectTopDesignUnits]', 'I[ElabSummary]',
      \ 'E[UndrivenInTerm-ML]', 'E[W110]', 'W[W287a]', 'W[W287b]'], 'message IDs are hexadecimal')
call TEqual(map(cavim#eda#parse_moresimple(readfile(s:logs . '/syntax.rpt'), '/w'), 'v:val.type . v:val.lnum'),
      \ ['E2', 'E4'], 'fatal messages are errors')
" Every severity: the group and the columns as SpyGlass T-2022.06 lays them out.
let s:head = 'ID       Rule       Alias      Severity            File    Line    Wt      Message'
let s:row = '[%X]      RULE_1                %-20sa.sv    3       1000    text'
let s:names = ['Fatal', 'Error', 'Syntax', 'SynthesisError', 'ElaborationError', 'InternalError', 'SyntaxWarning', 'SynthesisWarning', 'Warning', 'Info']
let s:group = ['############### FATAL MESSAGES ############### ', s:head, printf(s:row, 0, 'Unheard'),
      \ '############### BuiltIn -> RuleGroup=Design Read ###############', s:head] + map(copy(s:names), 'printf(s:row, v:key + 1, v:val)')
call TEqual(join(map(cavim#eda#parse_moresimple(s:group, '/w'), 'v:val.type'), ''), 'E' . 'EEEEEE' . 'WWWI', 'group FATAL MESSAGES, then the severities')

let s:dir = TCopyFixture('eda_proj')
execute 'edit' s:dir . '/rtl/m_leaf.sv'
call writefile(['#!/bin/sh', 'd=$(dirname "$3")/cavim/consolidated_reports/t', 'mkdir -p "$d"',
      \ 'cp "$CV_FAKE_LOG" "$d/moresimple.rpt"', 'exit $CV_FAKE_EXIT'], s:dir . '/spyglass.sh')
call writefile(['#!/bin/sh', 'prev=""', 'for a in "$@"; do [ "$prev" = "-l" ] && log="$a"; prev="$a"; done',
      \ 'sleep ${CV_FAKE_SLEEP:-0}', 'cp "$CV_FAKE_LOG" "$log"', 'exit $CV_FAKE_EXIT'], s:dir . '/vcs.sh')
call setfperm(s:dir . '/spyglass.sh', 'rwxr-xr-x')
call setfperm(s:dir . '/vcs.sh', 'rwxr-xr-x')
call cavim#config_set({'eda': {'spyglass': s:dir . '/spyglass.sh', 'vcs': s:dir . '/vcs.sh', 'open_quickfix': 0}})
function! s:run(command, log, status) abort
  let $CV_FAKE_LOG = a:log
  let $CV_FAKE_EXIT = a:status
  execute a:command
  call cavim#eda#wait(a:command =~# '^Vcs' ? 'VCS' : 'SpyGlass', 20000)
  return cavim#eda#last_summary()
endfunction
call TEqual(s:run('SpyGlass', s:logs . '/syntax.rpt', 6), 'SpyGlass: 2 error(s), 0 warning(s), 0 info (exit 6)', 'exit status shown')
SpyGlassReport
call TEqual(cavim#eda#last_summary(), 'SpyGlass: 2 error(s), 0 warning(s), 0 info (exit 6)', ':SpyGlassReport says the same')
call TMatch(s:run('SpyGlass', s:logs . '/hex_ids.rpt', 0), '^SpyGlass: 2 error(s), 2 warning(s), 2 info (hidden; [^)]*)$', 'all messages counted')
call writefile(map(copy(s:hex), 'substitute(v:val, "^\\[3\\]", "<3>", "")'), s:dir . '/odd.rpt')
execute 'SpyGlassReport' s:dir . '/odd.rpt'
call TMatch(cavim#eda#last_summary(), '(the report counts 6 messages, 5 could be read)$', 'a row that is not understood is not dropped silently')

" ---- VCS: a C model that does not compile -----------------------------------------
let s:c = readfile(s:logs . '/vcs_c_model.log')
call TEqual(s:run('Vcs model.c', s:logs . '/vcs_c_model.log', 2), 'VCS: 2 error(s), 0 warning(s), 0 info (exit 2)', 'a failed run has an error')
let s:log = cavim#eda#job_info('VCS').vcs_log
function! s:row(i) abort
  let l:it = getqflist()[a:i]
  return [l:it.type, fnamemodify(bufname(l:it.bufnr), ':p'), l:it.lnum, l:it.text]
endfunction
call TEqual(s:row(0), ['E', s:log, len(s:c), 'VCS exited 2 without an Error-[...] message; the end of its log is below'], 'says why there is none')
call TEqual(s:row(1), ['E', '/work/proj/p3/model.c', 1, 'error: expected expression before ‘;’ token'],
      \ "gcc's message at its place, the wrapped line joined")
call TEqual(map(getqflist()[2 :], '[v:val.lnum, v:val.text]'), map(range(len(s:c) - 30, len(s:c) - 1), '[v:val + 1, s:c[v:val]]'), 'the end of the log')
VcsLog
call TEqual(cavim#eda#last_summary(), 'VCS: 2 error(s), 0 warning(s), 0 info (exit 2)', ':VcsLog says the same')
call writefile(["collect2: x", "top.o: In function `main':", "top.c:(.text+0x1): undefined reference to `c_model'"], s:dir . '/link.log')
call s:run('Vcs', s:dir . '/link.log', 2)
call TEqual(s:row(1)[1 :], [cavim#eda#job_info('VCS').vcs_log, 3, "top.c:(.text+0x1): undefined reference to `c_model'"], 'linker')
call TEqual(s:run('Vcs', TTestdata('eda_logs/vcs_error.log'), 255), 'VCS: 1 error(s), 0 warning(s), 0 info (exit 255)', 'with an Error-[...]: as before')
call TEqual(s:run('Vcs', s:logs . '/vcs_c_model.log', 0), 'VCS: 0 error(s), 0 warning(s), 0 info', 'exit 0: nothing added')

" ---- VCS: missing modules --------------------------------------------------------------
call TEqual(map(cavim#eda#parse_vcs_log(readfile(s:logs . '/vcs_urmi.log'), '/w'), 'v:val.lnum . v:val.text'),
      \ map(['2 foo u0', '3 bar u1[3:0]', '4 foo u_a_long_instance_name', '5 \esc.mod \u+3', '7 foo g[0].u_g', '7 foo g[1].u_g',
      \ '9 pmod u_none', '10 foo u_pos'], 'substitute(v:val, " ", "[URMI] Unresolved modules: ", "")'), 'module and instance named')

" ---- :CvStop ----------------------------------------------------------------------------
let $CV_FAKE_SLEEP = 30
let $CV_FAKE_LOG = s:logs . '/vcs_urmi.log'
Vcs
messages clear
CvStop nosuch
call TMatch(execute('messages'), 'CvStop: unknown tool nosuch (VCS, SpyGlass or Verdi)', 'unknown tool')
call TTrue(cavim#eda#running('VCS'), 'and nothing stopped')
CvStop vcs
call cavim#eda#wait('VCS', 20000)
call TEqual(cavim#eda#job_info('VCS').state, 'stopped', 'lower case stops it')
messages clear
CvStop verdi
call TMatch(execute('messages'), 'Verdi: not running', 'Verdi is a tool too')
call TEqual([cavim#complete_eda_tool('v', '', 0), cavim#complete_eda_tool('sp', '', 0)], [['VCS', 'Verdi'], ['SpyGlass']], 'completion in lower case')

" ---- a popup terminal (fzf) has the focus when the run ends ------------------------------
let $CV_FAKE_SLEEP = 1
let $CV_FAKE_EXIT = 255
call cavim#config_set({'eda': {'open_quickfix': 1}})
cclose
let s:win = win_getid()
Vcs
let s:term = term_start(['sleep', '60'], {'hidden': 1, 'term_finish': 'close'})
let s:popup = popup_create(s:term, {'minwidth': 40, 'minheight': 5})
call TEqual(win_gettype(), 'popup', 'setup: focus in the popup')
messages clear
call cavim#eda#wait('VCS', 20000)
sleep 500m
call TEqual(json_decode(readfile(cavim#eda#job_info('VCS').run.dir . '/run.json')[0]).state, 'finished', 'recorded')
call TEqual(g:cavim_last_notify, 'VCS: 8 error(s), 0 warning(s), 0 info (exit 255)', 'told')
call TFalse(execute('messages') =~# 'E\d\+:\|Error detected', 'no error: ' . execute('messages'))
call TEqual([getqflist({'winid': 0}).winid, win_gettype()], [0, 'popup'], 'the popup is left alone')
call job_stop(term_getjob(s:term), 'kill')
for s:n in range(100)
  if getqflist({'winid': 0}).winid
    break
  endif
  sleep 50m
endfor
call TTrue(getqflist({'winid': 0}).winid > 0, 'list opened once the popup is closed')
call TEqual(win_getid(), s:win, 'focus stays in the editor')
call TDone('test_eda_failures')
