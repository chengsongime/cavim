" Looking whether a key was typed, as a command does that waits for the server,
" comes back at once, also when another process gets the CPU in the middle of it
" (scripts/el7/vim-patches/0002: Vim waited for a key then).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

call TTrue(has('terminal'), 'a Vim with terminal windows')
let s:dir = tempname()
call mkdir(s:dir)
execute 'cd' fnameescape(s:dir)
call writefile(['while !filereadable("enough")', '  for g:i in range(1000)', '    call getchar(1)', '  endfor', 'endwhile', 'qall!'], 'look.vim')
let s:term = term_start([v:progpath, '-Nu', 'NONE', '-i', 'NONE', '-n', '-S', 'look.vim'], {'term_rows': 10, 'term_cols': 60})
" Take the CPU away from it for two milliseconds, again and again.  It has always
" something to do, so it waits for a key when it sleeps for two seconds.
call writefile(['i=0; while [ $i -lt 1500 ]; do i=$((i + 1))',
      \ '  kill -STOP $1; sleep 0.002; kill -CONT $1; sleep 0.001; n=0',
      \ '  while read -r _ _ state _ < /proc/$1/stat && [ "$state" = S ]; do',
      \ '    n=$((n + 1)); [ $n -lt 200 ] || { echo "$i" > waits; exit; }; sleep 0.01',
      \ '  done', 'done', 'echo "$i" > enough'], 'stop.sh')
let s:job = job_start(['sh', 'stop.sh', job_info(term_getjob(s:term)).process])
while job_status(s:job) ==# 'run'
  sleep 20m
endwhile
let s:done = filereadable('enough') && !filereadable('waits')
if execute('version') =~# 'Modified by Cavim'
  call TTrue(s:done, 'the Vim that looks for a key goes on without one')
else
  call TNote('not the Vim of the bundle: ' . (s:done ? 'it went on' : 'it waited for a key'))
endif
call job_stop(term_getjob(s:term), 'kill')
call TDone('test_look_for_key')
