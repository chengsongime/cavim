" Verdi's "edit source" gives gvim the keyboard, also under a real window
" manager.  Two gvims on an X server of their own, managed by
" metacity (GNOME 2 / RHEL): "gvim" is the editor, "other" stands for Verdi.
" Both get real key presses, as focus stealing prevention compares when each
" was last used.  foreground() alone fails here; that is checked too, so the
" test cannot pass just because the window manager lets everything through.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

" In a terminal Vim there is no window to activate.
call TEqual(cavim#verdi#activate_command(), [], 'no window: only foreground()')

let s:py = get(filter(['/usr/bin/python3', '/usr/bin/python2', '/usr/bin/python'], 'executable(v:val)'), 0, '')
let s:missing = filter(['Xvfb', 'metacity'], '!executable(v:val)')
if empty(s:py) | call add(s:missing, 'python') | endif
if !has('gui') | call add(s:missing, 'a Vim with GUI') | endif
if !empty(s:missing)
  call TNote('SKIPPED window manager part: no ' . join(s:missing, ', '))
  call TDone('test_verdi_focus')
endif

let s:root = expand('<sfile>:p:h:h')
let s:helper = s:root . '/autoload/cavim/activate.py'
let s:tmp = tempname()
call mkdir(s:tmp, 'p')
let s:io = {'in_io': 'null', 'out_io': 'null', 'err_io': 'null'}
let s:jobs = []

" Xvfb picks a free display itself.
call add(s:jobs, job_start(['sh', '-c', 'exec Xvfb -displayfd 3 -screen 0 1200x900x24 3>' . shellescape(s:tmp . '/display')], s:io))
let s:n = 0
while s:n < 100 && (!filereadable(s:tmp . '/display') || empty(readfile(s:tmp . '/display')))
  sleep 100m
  let s:n += 1
endwhile
let s:display = $DISPLAY
let $DISPLAY = ':' . get(readfile(s:tmp . '/display'), 0, '')
call TMatch($DISPLAY, '^:\d\+$', 'Xvfb started')
call add(s:jobs, job_start(['metacity', '--sm-disable'], s:io))

" 'encoding' as the bundle's vimrc sets it: gvim does not run with a Chinese one.  Without ~/.vim.
call writefile(['set nocompatible', 'set encoding=utf-8', 'let &runtimepath = ' . string(s:root) . ' . "," . $VIMRUNTIME', 'let &packpath = ' . string(&packpath)], s:tmp . '/rc.vim')
function! s:gvim(name) abort
  call add(s:jobs, job_start([v:progpath, '-g', '-f', '-u', s:tmp . '/rc.vim', '-i', 'NONE', '-U', 'NONE',
        \ '--servername', a:name], s:io))
  for l:i in range(150)
    let l:id = s:expr(a:name, 'v:windowid')
    if l:id =~# '^\d\+$' && l:id > 0
      return l:id
    endif
    sleep 100m
  endfor
  return 0
endfunction
function! s:expr(name, expr) abort
  return trim(system(shellescape(v:progpath) . ' --servername ' . a:name . ' --remote-expr ' . shellescape(a:expr) . ' 2>/dev/null'))
endfunction
function! s:drive(...) abort
  return trim(system(join(map([s:py, s:root . '/tests/focus_drive.py', s:helper] + a:000, 'shellescape(v:val)')) . ' 2>&1'))
endfunction
" [focused, top, workspace] with names for the two windows; waits for a:want.
function! s:state(want) abort
  for l:i in range(50)
    let l:s = split(s:drive('state'))
    let l:got = map(l:s[:1], 'get(s:names, v:val, v:val)') + l:s[2:]
    if l:got == a:want
      break
    endif
    sleep 100m
  endfor
  return l:got
endfunction

let s:tag = 'LVF' . getpid()
let s:gvim = s:gvim(s:tag . 'G')
let s:other = s:gvim(s:tag . 'O')
let s:names = {s:gvim: 'gvim', s:other: 'other'}
call TEqual(len(s:names), 2, 'two gvims, two windows')

" The user worked in gvim, then in the other window.
function! s:work() abort
  call s:drive('use', s:gvim)
  call TEqual(s:state(['gvim', 'gvim', '0']), ['gvim', 'gvim', '0'], 'working in gvim')
  call s:drive('use', s:other)
  call TEqual(s:state(['other', 'other', '0']), ['other', 'other', '0'], 'then in the other window')
endfunction

call s:work()
call s:expr(s:tag . 'G', 'foreground()')
sleep 1500m
call TEqual(s:state(['gvim', 'gvim', '0'])[0], 'other', 'foreground() alone: the focus stays in the other window')

call s:work()
call s:expr(s:tag . 'G', 'cavim#verdi#raise()')
call TEqual(s:state(['gvim', 'gvim', '0']), ['gvim', 'gvim', '0'], 'raise(): gvim on top with the focus')

call s:work()
call s:expr(s:tag . 'G', 'execute("suspend")')
sleep 500m
call s:drive('use', s:other)
call s:expr(s:tag . 'G', 'cavim#verdi#raise()')
call TEqual(s:state(['gvim', 'gvim', '0']), ['gvim', 'gvim', '0'], 'raise(): a minimized gvim comes back')

call s:work()
call s:drive('move', s:gvim, '1')
sleep 500m
call s:drive('use', s:other)
call TEqual(s:state(['other', 'other', '0'])[2], '0', 'gvim on workspace 1, the user on 0')
call s:expr(s:tag . 'G', 'cavim#verdi#raise()')
call TEqual(s:state(['gvim', 'gvim', '1']), ['gvim', 'gvim', '1'], 'raise(): goes to the workspace of gvim')

for s:job in reverse(s:jobs)
  call job_stop(s:job)
endfor
let $DISPLAY = s:display
call TDone('test_verdi_focus')
