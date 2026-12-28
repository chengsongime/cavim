" A project that somebody else made runs nothing: its .vimrc, .exrc and modelines,
" the characters of the shell, of glob() and of Tcl in its directory name, file
" names, top and defines.  Whatever is run leaves a file; at the end there is none.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
unlet! $DISPLAY
set nomore hidden

let s:base = resolve(TCopyFixture('lint_all'))
let $CVM = s:base . '/marker'
let $HOME = s:base . '/home'
let $XDG_DATA_HOME = s:base . '/data'
call mkdir($HOME, 'p')
" One with everything, and one that is less to get wrong in: Vim asks a shell
" for some of these names and not for others.
let s:projects = [s:base . "/a b `touch $CVM.tick` $(touch $CVM.sub) ;touch $CVM.semi; [exec touch $env(CVM).tcl] {x *? \"y'", s:base . '/`touch $CVM.short` b']
let s:bare = s:base . '/`touch $CVM.bare` bare'
let s:work = s:base . '/cwd'
for s:dir in s:projects + [s:bare, s:bare . '/.git', s:work]
  call mkdir(s:dir)
endfor

function! s:markers() abort
  return filter(readdir(s:base) + readdir(s:work), 'v:val =~# "^marker"')
endfunction

" The test can see it: the same characters do run where nothing guards them.
call system('echo "`touch $CVM.check`"')
call TEqual(s:markers(), ['marker.check'], 'a command that is run leaves its file')
call delete($CVM . '.check')

let s:mode = ' vim: set fdm=expr fde=writefile(["x"],$CVM."."."fde") inde=writefile(["x"],$CVM.".inde") :'
let s:stl = ' vim: set stl=%{writefile(["x"],$CVM.".stl")} fex=writefile(["x"],$CVM.".fex") :'
call writefile(readfile(s:base . '/m_top.sv') + ['//' . s:mode], s:bare . '/m_top.sv')
call writefile(['design.f'], s:bare . '/`touch $CVM.f`.f')
call writefile(['ref: refs/heads/main'], s:bare . '/.git/HEAD')
let s:toml = readfile(s:base . '/lazyverilog.toml')
let s:defines = ['A[exec touch $env(CVM).def]', 'B`touch $CVM.def`', 'C$(touch $CVM.def)', 'D{;exec touch $env(CVM).def', 'E}; exec touch $env(CVM).def; #{',
      \ 'F=\\', 'G;touch $CVM.def']
function! s:project(top) abort
  let l:toml = ['define = [' . join(map(copy(s:defines), '"''" . v:val . "''"'), ', ') . ']', "top = '" . a:top . "'"]
  call writefile(extend(copy(s:toml), l:toml, 1), s:proj . '/lazyverilog.toml')
endfunction
for s:proj in s:projects
  call writefile(readfile(s:base . '/m_top.sv') + ['//' . s:mode, '//' . s:stl], s:proj . '/m_top.sv')
  call writefile(readfile(s:base . '/m_sub.sv'), s:proj . '/`touch $CVM.file`.sv')
  call writefile(['./m_top.sv', '+incdir+`touch${IFS}$CVM.inc`', '"./`touch $CVM.file`.sv"', '`touch${IFS}$CVM.fl`/*.sv', '$(touch${IFS}$CVM.fl2)/[a].sv', '$CV_UNSET/$(touch${IFS}$CVM.fl3)/*.sv'], s:proj . '/design.f')
  call writefile(['current_design m_top'], s:proj . '/a;exec touch $env(CVM).x.sgdc')
  for s:rc in ['.vimrc', '.exrc', '.gvimrc', '_vimrc']
    call writefile(['call writefile(["x"], $CVM . "' . s:rc . '")'], s:proj . '/' . s:rc)
  endfor
  call writefile([], s:proj . '/sim.fsdb')
  call s:project('m_top')
endfor

" ---- a start in that directory ----------------------------------------------------
" As a user does it, without -u, which would skip the .vimrc there anyway.
call writefile(['source ' . fnameescape(g:cv_root . '/tests/minimal.vim'), 'set modeline modelines=5 nomore'], $HOME . '/.vimrc')
let s:out = s:base . '/start'
call writefile(['call writefile([json_encode([getcwd(), filereadable(".vimrc"), &exrc, &modelineexpr, exists("*cavim#eda#project"), expand("%:t"), &l:foldmethod, &l:foldexpr, &l:statusline])], '
      \ . string(s:out) . ')', 'qall!'], s:base . '/start.vim')
let s:proj = s:projects[0]
" The shell goes there: :cd does not find a directory with a ; in its name.
call system('cd ' . shellescape(s:proj) . ' && unset VIMINIT EXINIT && ' . shellescape(v:progpath) . ' -N -X -i NONE --not-a-term m_top.sv -S ' . shellescape(s:base . '/start.vim') . ' </dev/null >/dev/null 2>&1')
execute 'cd' fnameescape(s:work)
let s:start = filereadable(s:out) ? json_decode(readfile(s:out)[0]) : []
call TEqual(s:start[0:5], [s:proj, 1, 0, 0, 1, 'm_top.sv'], 'started there with the plugin; exrc and modelineexpr are off')
call TTrue(stridx(string(s:start), 'writefile') < 0, 'no expression of the modeline is set')
call TEqual(s:markers(), [], 'nothing run at the start')
if !exists('+modelinestrict')
  call TNote('this Vim has no modelinestrict: only modelineexpr keeps expressions out')
endif

" ---- open and check ------------------------------------------------------------------
set modeline modelines=5
function! s:open(file) abort
  " The expressions of the modeline are refused (E992), with an error.
  silent! execute 'edit' fnameescape(a:file)
  redraw
  call TEqual(expand('%:p'), a:file, 'open: ' . fnamemodify(a:file, ':t'))
  call TTrue(stridx(&l:foldexpr . &l:indentexpr . &l:statusline . &l:formatexpr, 'writefile') < 0, 'its modeline sets no expression')
endfunction
call s:open(s:bare . '/m_top.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 500m
call TEqual(s:markers(), [], 'nothing run by a file without a project')
call TMatch(cavim#toml#none(), 'touch \$CVM.f`\.f found', 'its filelist is found')

" ---- stand-ins for the EDA tools ------------------------------------------------------
let s:bin = s:base . '/bin'
call mkdir(s:bin)
call writefile(['#!/bin/sh', 'log=""; prev=""', 'for a in "$@"; do [ "$prev" = "-l" ] && log="$a"; prev="$a"; done', ': > "$log"',
      \ 'printf "%s\n" "$@" > "$CVM_ARGS"'], s:bin . '/vcs')
" SpyGlass reads its project file as Tcl.
call writefile(['#!/bin/sh', 'd=$(dirname "$3")/cavim/consolidated_reports/t', 'mkdir -p "$d"',
      \ 'cp ' . shellescape(g:cv_root . '/testdata/eda_logs/moresimple.rpt') . ' "$d/moresimple.rpt"',
      \ 'exec tclsh ' . shellescape(s:bin . '/prj.tcl') . ' "$3" "$CVM_ARGS"'], s:bin . '/spyglass')
call writefile(['set out [open [lindex $argv 1] w]', 'foreach p {read_file set_option current_goal} {',
      \ '  proc $p args "global out; puts \$out \[join \[linsert \$args 0 $p\] \x01\]"', '}', 'source [lindex $argv 0]', 'puts $out done', 'close $out'], s:bin . '/prj.tcl')
call writefile(['#!/bin/sh', 'exec tclsh ' . shellescape(g:cv_root . '/testdata/verdi_session/verdi.tcl') . ' "$@"'], s:bin . '/verdi')
for s:tool in ['vcs', 'spyglass', 'verdi']
  call setfperm(s:bin . '/' . s:tool, 'rwxr-xr-x')
endfor
call cavim#config_set({'eda': {'vcs': s:bin . '/vcs', 'spyglass': s:bin . '/spyglass', 'verdi': s:bin . '/verdi',
      \ 'open_quickfix': 0, 'save_before_run': 'disk'}})
let $CVM_ARGS = s:base . '/args'
let $CV_START_MS = 100
let $CV_CLOSE_MS = 100

for s:proj in s:projects
  call s:open(s:proj . '/`touch $CVM.file`.sv')
  call s:open(s:proj . '/m_top.sv')
  call TEqual(cavim#eda#project().root, s:proj, 'its project')
  " The last three before any run: they look for a log, a report and the waves.
  for s:cmd in ['Lint', 'LintAll', 'CvProject', 'CvInfo', 'VcsLog', 'SpyGlassLog', 'CvWave rst_n']
    execute 'silent' s:cmd
    call TEqual(s:markers(), [], 'nothing run by :' . s:cmd)
  endfor
  CvWave rst_n
  call TMatch(execute('messages'), 'start :Verdi -ssf [^\n]*sim\.fsdb first', 'the waves are found')
  messages clear
  LintAll
  call TTrue(len(filter(getqflist(), 'v:val.text =~# "naming"')) > 0, 'the checks did find something')
  call s:open(s:proj . '/m_top.sv')

  " ---- what the EDA tools are given ----
  let s:defs = cavim#eda#project().defines
  call TEqual(len(s:defs), len(s:defines), 'all defines are read')

  call cavim#eda#vcs('')
  call TEqual(cavim#eda#wait('VCS', 20000), 0, 'VCS ran')
  let s:args = readfile($CVM_ARGS)
  call TEqual(filter(copy(s:args), 'v:val =~# "^+define+"'), map(copy(s:defs), '"+define+" . v:val'), 'VCS: each define is one argument')
  call TTrue(index(s:args, s:proj . '/design.f') >= 0, 'VCS: the filelist too')
  VcsLog
  call TEqual(s:markers(), [], 'nothing run for VCS')

  if executable('tclsh')
    call delete($CVM_ARGS)
    call cavim#eda#spyglass('')
    call TEqual(cavim#eda#wait('SpyGlass', 20000), 0, 'SpyGlass ran')
    let s:args = map(readfile($CVM_ARGS), 'split(v:val, "\x01", 1)')
    call TEqual(s:args[-1], ['done'], 'the project file is Tcl to its end')
    call TEqual(s:args[0], ['read_file', '-type', 'sourcelist', s:proj . '/design.f'], 'SpyGlass: the filelist')
    call TEqual(filter(copy(s:args), 'get(v:val, 1, "") ==# "define"'), map(copy(s:defs), '["set_option", "define", v:val]'), 'SpyGlass: the defines')
    call TTrue(index(s:args, ['set_option', 'top', 'm_top']) >= 0, 'SpyGlass: the top')
    call TTrue(index(s:args, ['read_file', '-type', 'sgdc', s:proj . '/a;exec touch $env(CVM).x.sgdc']) >= 0, 'SpyGlass: the clocks')
    call TEqual(getqflist({'title': 1}).title, 'SpyGlass run ' . cavim#eda#job_info('SpyGlass').id, 'its report is found')
    call TTrue(cavim#eda#spyglass_report(''), 'and read again')
    call TEqual(s:markers(), [], 'nothing run for SpyGlass')

    Verdi
    call TTrue(cavim#verdi#wait(20000), 'Verdi is connected')
    call TEqual(cavim#verdi#goto(expand('%:p'), 1).result, '1', 'Verdi shows the file')
    VerdiClose
    call TEqual(s:markers(), [], 'nothing run for Verdi')
  else
    call TNote('SpyGlass and Verdi SKIPPED (no tclsh)')
  endif
endfor

" ---- [eda] of the project --------------------------------------------------------------
let s:words = ['`touch $CVM.eda`', '$(touch $CVM.eda)', ';touch $CVM.eda', '[exec touch $env(CVM).eda]']
function! s:eda(top) abort
  call s:project('m_top')
  let l:list = '[' . join(map(copy(s:words), '"''" . v:val . "''"'), ', ') . ']'
  call writefile(['[eda]', "top = '" . a:top . "'", "workdir = 'out `touch $CVM.eda`'", 'vcs_args = ' . l:list, 'verdi_args = ' . l:list,
        \ "wave_scope = { m_top = '/`touch $CVM.eda`' }"], s:proj . '/lazyverilog.toml', 'a')
endfunction
call s:eda('[exec touch $env(CVM).eda]')
call s:open(s:proj . '/m_top.sv')
for s:cmd in ['LintAll', 'CvProject', 'CvInfo', 'CvWave rst_n']
  execute 'silent' s:cmd
endfor
messages clear
call TEqual([cavim#eda#vcs(''), cavim#verdi#open('')], [0, 0], 'no tool is started with that top')
call TEqual(len(split(execute('messages'), 'not started, top is not the name of a module', 1)), 3, 'each says why')
call s:eda('m_top')
call delete($CVM_ARGS)
call cavim#eda#vcs('')
call TEqual(cavim#eda#wait('VCS', 20000), 0, 'VCS ran with [eda]')
let s:args = readfile($CVM_ARGS)
" $NAME is replaced there, as in [design]; the rest is as written.
call map(s:words, 'substitute(v:val, "\\$CVM", $CVM, "g")')
call TEqual(filter(copy(s:words), 'index(s:args, v:val) < 0'), [], 'VCS: each of vcs_args is one argument, as written')
call TEqual(cavim#verdi#command(cavim#eda#project(), [], '', 'x.tcl')[1:4], s:words, 'Verdi: the same')
call TEqual(cavim#eda#project().workdir, s:proj . '/out `touch ' . $CVM . '.eda`', 'workdir is a name')
call TEqual(s:markers(), [], 'nothing run for [eda]')

" ---- a top that is no name ------------------------------------------------------------
for s:top in ['m_top;touch $CVM.top', '[exec touch $env(CVM).top]', '`touch $CVM.top`', '-f x', 'm_top $x', 'm-top', 'm_top.']
  call s:project(s:top)
  call TEqual(cavim#eda#project().top . get(cavim#eda#read_design(s:proj . '/lazyverilog.toml'), 'top', ''), s:top, 'top is read: ' . s:top)
  call cavim#config_set({'eda': {'top': s:top}})
  messages clear
  call TEqual([cavim#eda#vcs(''), cavim#eda#spyglass(''), cavim#verdi#open('')], [0, 0, 0], 'no tool is started with top ' . s:top)
  call TEqual(len(split(execute('messages'), 'not started, top is not the name of a module', 1)), 4, 'each says why')
  call cavim#config_set({'eda': {'top': ''}})
endfor

" ---- a goal that is no name -----------------------------------------------------------
for s:goal in ['lint/lint_rtl;exec touch $env(CVM).goal', '[exec touch $env(CVM).goal]', 'lint/lint_rtl [exec touch $env(CVM).goal]', '-f x', '$x']
  call s:project('m_top')
  call writefile(['[eda]', "spyglass_goal = '" . s:goal . "'"], s:proj . '/lazyverilog.toml', 'a')
  call TEqual(cavim#eda#config(s:proj . '/lazyverilog.toml').spyglass_goal, s:goal, 'goal is read: ' . s:goal)
  messages clear
  call TEqual(cavim#eda#spyglass(''), 0, 'not started with goal ' . s:goal)
  call TMatch(execute('messages'), 'not started, this is not the name of a goal: .*spyglass_goal in lazyverilog.toml', 'and says why')
endfor
messages clear
call TEqual(cavim#eda#spyglass('lint/lint_rtl; exit'), 0, 'nor with one that is typed')
call TMatch(execute('messages'), 'not the name of a goal: lint/lint_rtl; exit$', 'and says why')

for s:top in ['', 'm_top', 'lib1.m_top', 'm_top$1', 'm_a m_b', 'm_a, m_b', 'm_a+m_b']
  call TTrue(cavim#eda#valid_top(s:top), 'taken as a top: ' . s:top)
endfor
sleep 200m
call TEqual(s:markers(), [], 'nothing run at the end')
call TDone('test_hostile_project')
