" Driver for test_typing_keys: runs inside a pseudo-terminal (script(1)), so that
" 'textwidth', undo, <Tab> and the messages behave as for a person who types.  Not a
" test on its own (no test_ prefix).
"
" $CV_DRIVE_PLAN is a JSON file: {file, steps: [[condition, keys], ...], out}.  The
" keys of a step are typed once its condition (an expression) is true, checked every
" 50 ms; a line of the form "=expression" records its value instead.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:plan = json_decode(join(readfile($CV_DRIVE_PLAN), "\n"))
let s:out = []
let s:waited = 0
execute 'edit' fnameescape(s:plan.file)
call TWaitForServer()

function! s:tick(timer) abort
  if empty(s:plan.steps)
    call writefile([json_encode({'seen': s:out, 'text': getline(1, '$')})], s:plan.out)
    qall!
  endif
  let [l:cond, l:keys] = s:plan.steps[0]
  if !empty(l:cond) && !eval(l:cond) && s:waited < 15000
    let s:waited += 50
    return
  elseif s:waited >= 15000
    call add(s:out, 'timeout: ' . l:cond . ' (mode=' . mode() . ')')
  endif
  let s:waited = 0
  call remove(s:plan.steps, 0)
  if l:keys[0] ==# '='
    call add(s:out, eval(l:keys[1 :]))
  else
    call feedkeys(eval('"' . escape(l:keys, '"') . '"'), 't')
  endif
endfunction
call timer_start(50, function('s:tick'), {'repeat': -1})
call timer_start(60000, {-> writefile([json_encode({'seen': s:out + ['watchdog'], 'text': getline(1, '$')})], s:plan.out) + [execute('qall!')]})
