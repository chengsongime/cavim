" Tiny assertion helper for headless Vim tests.
" Each test script is run as:  vim -Nu tests/minimal.vim -c 'source tests/test_x.vim'
" and ends by calling TDone().

let g:t_pass = 0
let g:t_fail = []
let g:t_notes = []

function! TNote(msg) abort
  call add(g:t_notes, a:msg)
endfunction

function! TTrue(cond, label) abort
  if a:cond
    let g:t_pass += 1
  else
    call add(g:t_fail, 'FAIL: ' . a:label)
  endif
endfunction

function! TFalse(cond, label) abort
  call TTrue(!a:cond, a:label)
endfunction

function! TEqual(actual, expected, label) abort
  if a:actual ==# a:expected
    let g:t_pass += 1
  else
    call add(g:t_fail, printf('FAIL: %s (expected %s, got %s)',
          \ a:label, string(a:expected), string(a:actual)))
  endif
endfunction

function! TMatch(str, pat, label) abort
  if a:str =~# a:pat
    let g:t_pass += 1
  else
    call add(g:t_fail, printf('FAIL: %s (no match for %s in %s)',
          \ a:label, a:pat, string(a:str)))
  endif
endfunction

" Test fixture root (absolute).  In the offline bundle scripts/run-tests.sh unpacks them.
function! TTestdata(...) abort
  let l:rel = a:0 ? join(a:000, '/') : ''
  return (empty($CAVIM_TESTDATA) ? g:cv_root . '/testdata' : $CAVIM_TESTDATA) . (empty(l:rel) ? '' : '/' . l:rel)
endfunction

" Is this EDA tool here to be run?  cavim-selftest leaves the real tools out unless
" it is asked for them: their licence and speed say nothing about the installation.
function! TTool(name) abort
  return empty($CAVIM_TEST_NO_EDA) && executable(a:name)
endfunction

" Copy testdata/<name> into a fresh scratch directory and return its path.
" Tests edit buffers and may save files; working on a copy keeps the fixtures
" pristine.
function! TCopyFixture(name) abort
  let l:src = TTestdata(a:name)
  let l:base = !empty($CAVIM_TEST_SCRATCH)
        \ ? $CAVIM_TEST_SCRATCH
        \ : (empty($TMPDIR) ? '/tmp' : $TMPDIR) . '/cavim-tests-' . trim(system('id -u')) . '/scratch'
  call mkdir(l:base, 'p')
  let l:dir = l:base . '/' . a:name . '-' . getpid() . '-' . reltimestr(reltime())->substitute('[:. ]', '-', 'g')
  call mkdir(l:dir, 'p')
  call system('cp -r ' . shellescape(l:src) . '/. ' . shellescape(l:dir))
  return l:dir
endfunction

" Wait until the Cavim server is attached and ready (or timeout).
function! TWaitForServer(...) abort
  let l:timeout = a:0 ? a:1 : 15000
  let l:waited = 0
  while l:waited < l:timeout
    let l:srv = cavim#lsp#server()
    if !empty(l:srv) && get(l:srv, 'ready', 0)
      return 1
    endif
    sleep 100m
    let l:waited += 100
  endwhile
  return 0
endfunction

function! TWaitFor(bufnr, pat, ...) abort
  let l:timeout = a:0 ? a:1 : 5000
  let l:waited = 0
  while l:waited < l:timeout
    let l:lines = getbufline(a:bufnr, 1, '$')
    if match(l:lines, a:pat) >= 0
      return 1
    endif
    sleep 50m
    let l:waited += 50
  endwhile
  return 0
endfunction

" Send signal sig to a pid a test got from its own job (job_info().process).
" job_info().process is -1 once the job is gone, and kill(1) reads a negative
" pid as a process group: -1 would signal every process of this user.  A pid
" that is not a positive number fails the test and ends it; it never reaches
" kill.
function! TSignal(sig, pid) abort
  let l:pid = type(a:pid) == v:t_number ? a:pid : str2nr(a:pid)
  if l:pid < 2
    call TTrue(0, printf('a real pid for SIG%s (got %s)', a:sig, string(a:pid)))
    call TDone()
  endif
  call system('kill -' . a:sig . ' ' . l:pid)
endfunction

" The rest of the calling test in a terminal window of this size: where the width
" of the screen counts (without a terminal it is 80), or a key that never comes
" (/dev/null ends).  a:1: more environment.
function! TInTerminal(script, rows, cols, ...) abort
  if !empty($CV_IN_TERMINAL)
    return
  endif
  let l:term = term_start([v:progpath, '-Nu', g:cv_root . '/tests/minimal.vim', '-c', 'source ' . fnameescape(a:script)],
        \ {'env': extend({'CV_IN_TERMINAL': '1', 'TERM': 'xterm-256color'}, a:0 ? a:1 : {}),
        \ 'term_rows': a:rows, 'term_cols': a:cols, 'hidden': 1})
  let l:job = term_getjob(l:term)
  let l:asked = 0
  while job_status(l:job) ==# 'run'
    sleep 20m
    " Nobody presses ENTER here: say so after 5 s, not after the time limit.
    let l:screen = filter(map(range(1, a:rows), {_, n -> term_getline(l:term, n)}), {_, l -> l !~# '^\~\=\s*$'})
    let l:asked = get(l:screen, -1, '') =~# '^Press ENTER' ? l:asked + 1 : 0
    if l:asked > 250
      call job_stop(l:job, 'kill')
      call TTrue(0, 'stopped at "Press ENTER": ' . join(reverse(reverse(l:screen)[:3]), ' | '))
      call TDone(fnamemodify(a:script, ':t:r'))
    endif
  endwhile
  execute 'cquit' job_info(l:job).exitval
endfunction

" Print the result summary and exit.  Exit code 1 on failures.
function! TDone(...) abort
  let l:name = a:0 ? a:1 : expand('%:t')
  let l:summary = printf('%s: %d passed, %d failed', l:name, g:t_pass, len(g:t_fail))
  let l:lines = [l:summary]
  for l:f in g:t_fail
    call add(l:lines, '  ' . l:f)
  endfor
  for l:n in g:t_notes
    call add(l:lines, '  note: ' . l:n)
  endfor
  let l:out = !empty($CAVIM_TEST_RESULT)
        \ ? $CAVIM_TEST_RESULT
        \ : g:cv_root . '/tests/.last-result'
  call writefile(l:lines, l:out)
  for l:line in l:lines[:6]
    call writefile([l:line], '/dev/stdout', 'a')
  endfor
  if len(g:t_fail) > 0
    cquit 1
  endif
  qall!
endfunction
