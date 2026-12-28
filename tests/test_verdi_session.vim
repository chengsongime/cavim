" Starting, closing and talking to Verdi, with a stand-in that runs the
" plugin's own Tcl (testdata/verdi_session/verdi.tcl): restart while the old
" one closes, late replies, -ssf paths, preferences, one set of files per gvim.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
if !executable('tclsh')
  call TNote('needs tclsh')
  call TDone('test_verdi_session SKIPPED')
endif
" No server on the display of whoever runs the tests.
unlet! $DISPLAY
set nomore hidden
let s:dir = resolve(TCopyFixture('verdi_session'))
let s:exe = s:dir . '/verdi'
call writefile(['#!/bin/sh', 'exec tclsh ' . shellescape(s:dir . '/verdi.tcl') . ' "$@"'], s:exe)
call setfperm(s:exe, 'rwxr-xr-x')
let $CV_START_MS = 100
let $CV_CLOSE_MS = 500
let $XDG_DATA_HOME = s:dir . '/data'
let $HOME = s:dir . '/home'
call mkdir($HOME, 'p')
call cavim#config_set({'eda': {'verdi': s:exe, 'save_before_run': 'disk'}})
execute 'edit' s:dir . '/rtl/top.sv'
execute 'cd' s:dir

function! s:gone() abort
  for l:i in range(200)
    if !cavim#verdi#running()
      return 1
    endif
    sleep 50m
  endfor
endfunction

" ---- late replies: each answer belongs to its command ----------------------------
Verdi
call TTrue(cavim#verdi#wait(20000), 'connected')
call TEqual(cavim#verdi#send('expr {6*7}'), {'ok': 1, 'result': '42'}, 'round trip')
call TEqual(cavim#verdi#send('nosuch').ok, 0, 'errors are reported')
let g:cavim.test_verdi_timeout = 300
call TEqual(cavim#verdi#send('after 1000; set x slow'), {'ok': 0, 'result': 'no reply from Verdi'}, 'too slow')
unlet g:cavim.test_verdi_timeout
call TEqual(map(['expr 2+2', 'expr 3+3', 'expr 4+4'], 'cavim#verdi#send(v:val).result'), ['4', '6', '8'], 'not the reply to an older command')
call TEqual(cavim#verdi#send('string length {' . repeat('x', 300000) . '}').result, '300000', 'a line that arrives in pieces')

" ---- :Verdi while the old one closes, and just after --------------------------------
let s:old = cavim#verdi#state().job
VerdiClose
call TFalse(cavim#verdi#connected(), 'no more commands to the one that closes')
Verdi
call TEqual(job_status(s:old), 'dead', 'waited for the old one')
call TTrue(cavim#verdi#state().job isnot s:old && cavim#verdi#wait(20000), 'a new one started')
let $CV_START_MS = 4000
VerdiClose
call TTrue(s:gone(), 'closed')
Verdi
call TTrue(cavim#verdi#wait(20000), 'started right after the close: not killed by it')
let $CV_START_MS = 100
CvProfile fast
let g:cavim.test_confirms = [1]
let $CV_START_MS = 4000
Verdi
call TEqual(cavim#verdi#state().profile, 'fast', 'restart for the other profile')
call TTrue(cavim#verdi#wait(20000), 'it stays')
let $CV_START_MS = 100
CvProfile -
CvStop verdi
call TTrue(s:gone(), ':CvStop verdi closes it')

" ---- -ssf: relative to where it was typed, not to the filelist ------------------------
function! s:ssf() abort
  let l:cmd = cavim#verdi#state().cmd
  return l:cmd[index(l:cmd, '-ssf') + 1]
endfunction
let s:wave = s:dir . '/sim/wave.fsdb'
Verdi -ssf sim/wave.fsdb
call TEqual([s:ssf(), cavim#verdi#state().cwd], [s:wave, s:dir . '/sim'], 'from the current directory')
call TTrue(cavim#verdi#wait(20000), 'connected')
function! s:open(name) abort
  messages clear
  execute 'Verdi -ssf' a:name
  return execute('messages')
endfunction
" The stand-in has no nWave: its answer means the file was found.
call TMatch(s:open('sim/wave.fsdb'), 'Verdi: ERR: ', 'open Verdi: from the current directory')
call TMatch(s:open('wave.fsdb'), 'Verdi: ERR: ', 'open Verdi: from its own directory, as before')
call writefile(['wave'], $HOME . '/home.fsdb')
call TMatch(s:open('~/home.fsdb'), 'Verdi: ERR: ', 'open Verdi: ~')
call TMatch(s:open('nosuch.fsdb'), 'Verdi: cannot open nosuch.fsdb (looked in .*verdi_session', 'open Verdi: not found')
VerdiClose
call s:gone()
execute 'cd' s:dir . '/sim'
Verdi -ssf ~/home.fsdb
call TEqual(s:ssf(), $HOME . '/home.fsdb', '~')
VerdiClose
call s:gone()
execute 'cd' s:dir . '/rtl'
messages clear
Verdi -ssf nosuch.fsdb
call TMatch(execute('messages'), 'Verdi: cannot open nosuch.fsdb (looked in ', 'a missing waveform is said at once')
call TTrue(cavim#verdi#wait(20000), 'connected')
let s:t = reltime()
CvWave top.q
call TTrue(reltimefloat(reltime(s:t)) < 10, ':CvWave does not wait for it to load')
VerdiClose
call s:gone()

" ---- preferences Verdi saved when it closed ---------------------------------------------
" As :Verdi does with a Vim server (none here without a display).
let s:files = s:dir . '/files'
call mkdir(s:files . '/A', 'p')
call mkdir(s:files . '/B', 'p')
call writefile(['[Editor]', 'editorName = vi', '[Font]', 'size = 12'], $HOME . '/novas.rc')
let s:a = cavim#verdi#write_rc(s:files . '/A', 'GVIM')
call TMatch(join(readfile(s:a), "\n"), 'editorName = OtherEditor\n.*size = 12', 'starts from ~/novas.rc')
call writefile(['[Saved]', 'MaxTabNum = 13'], s:a, 'a')
call system('touch -d "+2 seconds" ' . shellescape(s:a))
let s:b = cavim#verdi#write_rc(s:files . '/B', 'GVIM1')
call TTrue(index(readfile(s:b), 'MaxTabNum = 13') > 0, 'kept for the next Verdi, in another project and gvim')
call TTrue(index(readfile(cavim#verdi#write_rc(s:files . '/A', 'GVIM')), 'MaxTabNum = 13') > 0, 'and for this one')
call writefile(['[Font]', 'size = 20'], $HOME . '/novas.rc')
let s:rc = readfile(cavim#verdi#write_rc(s:files . '/A', 'GVIM'))
call TTrue(index(s:rc, 'size = 20') > 0 && index(s:rc, 'MaxTabNum = 13') < 0, '~/novas.rc was edited: it counts')
call TEqual(readfile($HOME . '/novas.rc'), ['[Font]', 'size = 20'], '~/novas.rc is not written')

call setfperm(cavim#verdi#rc_dir(), 'r-xr-xr-x')
call mkdir(s:files . '/C', 'p')
call TEqual(cavim#verdi#write_rc(s:files . '/C', 'GVIM2'), s:files . '/C/novas-GVIM2.rc', 'no place for them: Verdi starts all the same')
call setfperm(cavim#verdi#rc_dir(), 'rwxr-xr-x')

" ---- two gvims on one project ---------------------------------------------------------------
call TTrue(s:a !=# s:b, 'an rc each')
call TMatch(join(readfile(s:files . '/A/cv-edit.sh')), "--servername 'GVIM' ", 'editor of the first gvim')
call TMatch(join(readfile(s:files . '/B/cv-edit.sh')), "--servername 'GVIM1' ", 'editor of the second')
call TMatch(join(readfile(s:b), "\n"), 'name = "' . s:files . '/B/cv-edit.sh"', 'and its rc names it')
execute 'cd' s:dir
let s:msg = s:dir . '/second'
call writefile(['source ' . fnameescape(g:cv_root . '/tests/lib.vim'),
      \ 'call cavim#config_set({"eda": {"verdi": ' . string(s:exe) . ', "save_before_run": "disk"}})',
      \ 'edit ' . fnameescape(s:dir . '/rtl/extra.sv'), 'Verdi', 'let g:up = cavim#verdi#wait(20000)',
      \ 'call writefile([g:up, cavim#verdi#state().port_file, cavim#verdi#state().port], ' . string(s:msg) . ')', 'qall!'], s:dir . '/second.vim')
Verdi
call system(shellescape(v:progpath) . ' -Nu ' . shellescape(g:cv_root . '/tests/minimal.vim') . ' -S ' . shellescape(s:dir . '/second.vim') . ' </dev/null >/dev/null 2>&1')
let s:second = filereadable(s:msg) ? readfile(s:msg) : ['no answer', '', '']
call TTrue(cavim#verdi#wait(20000), 'first connected')
call TEqual(s:second[0], '1', 'second connected')
call TTrue(s:second[1] !=# cavim#verdi#state().port_file && s:second[2] !=# cavim#verdi#state().port, 'each to its own Verdi')
VerdiClose
call s:gone()
call TDone('test_verdi_session')
