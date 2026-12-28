" The localhost port of a Verdi that :Verdi started takes commands only from
" one who knows the secret of this start; the secret is readable by the user
" alone and shows up nowhere else.  With the stand-in of test_verdi_session,
" which runs the plugin's own Tcl.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
unlet! $DISPLAY
set nomore hidden

" ---- the secret and its directory -------------------------------------------------
let s:base = resolve(TCopyFixture('verdi_session'))
let $XDG_DATA_HOME = s:base . '/data'
let $HOME = s:base . '/home'
call mkdir($HOME, 'p')
let s:one = s:base . '/one.secret'
call writefile(['old'], s:one)
call setfperm(s:one, 'rw-rw-rw-')
call TTrue(cavim#verdi#write_secret(s:one), 'secret written')
call TEqual(getfperm(s:one), 'rw-------', 'for the user only, also over an old file of another mode')
let s:first = readfile(s:one)
call TMatch(join(s:first, "\n"), '^\x\{64}$', '64 hexadecimal digits')
call cavim#verdi#write_secret(s:one)
call TTrue(readfile(s:one) !=# s:first, 'another one each time')
call TFalse(cavim#verdi#write_secret(s:base . '/nosuch/x.secret'), 'cannot be written: said so')

let s:work = s:base . '/work'
call mkdir(s:work . '/verdi/GVIM', 'p')
call setfperm(s:work . '/verdi/GVIM', 'rwxrwxrwx')
call TEqual([cavim#verdi#session_dir(s:work, 'GVIM'), getfperm(s:work . '/verdi/GVIM')], [s:work . '/verdi/GVIM', 'rwx------'],
      \ 'directory of an older version: closed to others')
call TEqual([cavim#verdi#session_dir(s:work, 'GVIM1'), getfperm(s:work . '/verdi/GVIM1')], [s:work . '/verdi/GVIM1', 'rwx------'],
      \ 'a new one too')
" The project belongs to another user.
call setfperm(s:work . '/verdi', 'r-xr-xr-x')
let s:own = cavim#verdi#session_dir(s:work, 'GVIM2')
call setfperm(s:work . '/verdi', 'rwxr-xr-x')
call TEqual([fnamemodify(s:own, ':h'), getfperm(s:own)], [cavim#verdi#rc_dir(), 'rwx------'], 'not writable: a directory of the user')
call writefile(['a file'], s:base . '/file')
let $XDG_DATA_HOME = s:base . '/file'
call TEqual(cavim#verdi#session_dir(s:base . '/file', 'GVIM'), '', 'no private directory at all')
let $XDG_DATA_HOME = s:base . '/data'

" The editor's name is text in Verdi's rc: a plain one below a directory that is not.
call writefile(['[Editor]'], $HOME . '/novas.rc')
call mkdir(s:base . '/a $(b)', 'p')
call TMatch(join(readfile(cavim#verdi#write_rc(s:base . '/a $(b)', 'GVIM')), "\n"),
      \ 'name = "' . s:base . '/data/cavim/verdi/cv-edit-GVIM.sh"', 'editor below a directory with blanks and $()')
call TEqual(getfperm(s:base . '/data/cavim/verdi/cv-edit-GVIM.sh'), 'rwxr-xr-x', 'that script is there')

if !executable('tclsh')
  call TNote('needs tclsh for the rest')
  call TDone('test_verdi_secret SKIPPED')
endif

" ---- words of a Tcl script ---------------------------------------------------------
let s:words = ['', 'plain', 'a b', '$HOME', '[exit 3]', 'a;exit 3', 'a{b', 'a}b', '}{', 'a\', 'a\\', '\{', '{*}x', '#x', '"q', 'a\nb',
      \ "a\nexit 3", "a\tb", "}\nexit 3\n{", 'A=\"x\"', '~x', 'D={1,2}', '工程 {', '} [exit 3] $x ; "']
let s:script = ['fconfigure stdout -encoding utf-8 -translation binary']
      \ + map(copy(s:words), {_, w -> 'puts -nonewline [binary format a* [encoding convertto utf-8 ' . cavim#eda#tcl_word(w) . ']]\0'})
call writefile(s:script, s:base . '/words.tcl')
" -encoding: CentOS 7 has no C.UTF-8, and Tcl would read the script as Latin-1.
call system('tclsh -encoding utf-8 ' . shellescape(s:base . '/words.tcl') . ' >' . shellescape(s:base . '/words'))
call TEqual(v:shell_error, 0, 'the script runs to its end')
call TEqual(split(join(readfile(s:base . '/words', 'b'), "\r"), "\n", 1)[:-2]->map('substitute(v:val, "\r", "\n", "g")'), s:words, 'each word as it was')

" ---- a connection ------------------------------------------------------------------
" The project's directory is hostile to Tcl too.
let s:dir = s:base . '/p {1 [exit 3] $x'
call mkdir(s:dir)
for s:name in ['rtl', 'sim', 'lazyverilog.toml', 'verdi.tcl']
  call rename(s:base . '/' . s:name, s:dir . '/' . s:name)
endfor
let s:exe = s:base . '/verdi'
call writefile(['#!/bin/sh', 'exec tclsh ' . shellescape(s:dir . '/verdi.tcl') . ' "$@"'], s:exe)
call setfperm(s:exe, 'rwxr-xr-x')
let $CV_START_MS = 100
let $CV_CLOSE_MS = 100
call cavim#config_set({'eda': {'verdi': s:exe, 'save_before_run': 'disk'}})
execute 'edit' fnameescape(s:dir . '/rtl/top.sv')
Verdi
call TTrue(cavim#verdi#wait(20000), 'connected with the secret')
call TEqual(cavim#verdi#send('set mark 1'), {'ok': 1, 'result': '1'}, 'commands work')
call TEqual(cavim#verdi#goto('/x/a{b [exit 3].sv', 3), {'ok': 1, 'result': '1'}, 'so does a jump to a file with such a name')
let s:v = cavim#verdi#state()
let s:secret_file = fnamemodify(s:v.port_file, ':h') . '/control.secret'
let s:secret = readfile(s:secret_file)[0]
call TEqual([getfperm(s:secret_file), getfperm(fnamemodify(s:secret_file, ':h'))], ['rw-------', 'rwx------'], 'secret and directory: the user only')

" Send parts to the port one after the other; [closed by Verdi, what it answered].
function! s:talk(parts, ms) abort
  let l:ch = ch_open('127.0.0.1:' . s:v.port, {'mode': 'raw', 'waittime': 3000})
  let l:answer = ''
  let l:t = reltime()
  " Verdi may close it between the look at its state and the use of it.
  try
    for l:part in a:parts
      if ch_status(l:ch) ==# 'open'
        call ch_sendraw(l:ch, l:part)
        " Verdi has read this part once it answers here.
        call cavim#verdi#send('set mark')
      endif
    endfor
  catch /^Vim\%((\a\+)\)\=:\%(E630\|E631\|E906\)/
  endtry
  try
    while ch_status(l:ch) ==# 'open' && empty(l:answer) && reltimefloat(reltime(l:t)) * 1000 < a:ms
      let l:answer .= ch_readraw(l:ch, {'timeout': 50})
    endwhile
  catch /^Vim\%((\a\+)\)\=:E906/
  endtry
  let l:closed = ch_status(l:ch) !=# 'open'
  if !l:closed
    call ch_close(l:ch)
  endif
  return [l:closed, trim(l:answer)]
endfunction

let s:evil = "1 set evil 1\n"
let s:before = g:t_pass + len(g:t_fail)
let s:wrong = (s:secret[0] ==# '0' ? '1' : '0') . s:secret[1 :]
for [s:what, s:parts] in items({
      \ 'no secret': [s:evil],
      \ 'an empty line': ["\n" . s:evil],
      \ 'a wrong secret': [s:wrong . "\n" . s:evil],
      \ 'a wrong last digit': [s:secret[:62] . (s:secret[63] ==# '0' ? '1' : '0') . "\n" . s:evil],
      \ 'a part of the secret': [s:secret[:31] . "\n" . s:evil],
      \ 'the secret and more': [s:secret . "0\n" . s:evil],
      \ 'the secret as a command': ['1 ' . s:secret . "\n" . s:evil],
      \ 'a line without an end': [repeat('x', 100000)],
      \ 'a pattern': ["*\n" . s:evil],
      \ 'Tcl': ["$cv_secret\n" . s:evil],
      \ 'the refused line first': [s:evil, s:secret . "\n", s:evil]})
  call TEqual(s:talk(s:parts, 10000), [1, ''], s:what . ': closed without an answer')
endfor
" An error in one of them would drop its assertion without a word.
call TEqual(g:t_pass + len(g:t_fail) - s:before, 11, 'all of them were tried')
call TEqual(cavim#verdi#send('info exists evil').result, '0', 'nothing of it was run')
" One that is right so far is not told apart from one that is wrong.
call TEqual([s:talk([s:secret[:9]], 300), s:talk([s:wrong[:9]], 300)], [[0, ''], [0, '']], 'a part: neither answer nor close')
call TEqual(s:talk([s:secret[:9], s:secret[10 :] . "\n" . "7 set good 1\n"], 10000), [0, 'RES 7 1'], 'the secret in two pieces')
call TEqual(cavim#verdi#send('set good').result, '1', 'and the first connection still works')

" ---- it is said nowhere --------------------------------------------------------------
call TEqual(stridx(join(s:v.cmd), s:secret), -1, 'not in the command line')
call TEqual(stridx(string(s:v), s:secret), -1, 'not in the state')
call TEqual(stridx(execute('messages') . g:cavim_last_notify, s:secret), -1, 'not in the messages')
call TEqual(split(system('grep -rlF -e ' . s:secret . ' ' . shellescape(s:base)), "\n"), [s:secret_file], 'in no other file, the log included')

" ---- a new start has a new one ------------------------------------------------------
VerdiClose
Verdi
call TTrue(cavim#verdi#wait(20000), 'connected again')
call TTrue(readfile(s:secret_file)[0] !=# s:secret, 'with another secret')
let s:v = cavim#verdi#state()
call TEqual(s:talk([s:secret . "\n" . s:evil], 10000), [1, ''], 'the old one is refused')

" ---- a wrong secret on this side -------------------------------------------------------
function! s:wait(cond) abort
  for l:i in range(400)
    if eval(a:cond)
      return 1
    endif
    sleep 50m
  endfor
  return 0
endfunction
VerdiClose
Verdi
" This gvim looks in a directory where the secret is another one.
let s:v = cavim#verdi#state()
let s:port_file = s:v.port_file
let s:v.port_file = s:base . '/other/control.port'
call mkdir(s:base . '/other')
call writefile([s:wrong], s:base . '/other/control.secret')
call TTrue(s:wait('filereadable(s:port_file)'), 'Verdi has a port')
call writefile(readfile(s:port_file), s:v.port_file)
call TTrue(s:wait('has_key(s:v, "ch") && !has_key(s:v, "pending")'), 'tried')
call TMatch(g:cavim_last_notify, 'Verdi: it closed the connection', 'said, not "ready"')
call TFalse(cavim#verdi#connected(), 'not connected')
VerdiClose
call TTrue(s:wait('!cavim#verdi#running()'), 'closed all the same')
call TDone('test_verdi_secret')
