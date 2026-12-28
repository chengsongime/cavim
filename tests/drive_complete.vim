" Driver for test_extras_snippet: runs inside a pseudo-terminal (script(1))
" so the completion popup, timers and snippet keys behave as for a user.
" Opens $CV_DRIVE_FILE at line 3, plays the steps of scenario $CV_DRIVE_CASE
" and writes what it saw plus the buffer to $CV_DRIVE_OUT.  Not a test on its
" own (no test_ prefix).
"
" Each step is [condition, action] or [condition, action, retry keys]: the
" action runs once the condition (a funcref, or 0 for none) is true, checked
" every 100 ms.  While waiting, the retry keys are typed every 3 s, as a
" person would type on when no popup shows up (logged as "retry").  A step
" that waits longer than 15 s is recorded as a timeout and the run continues,
" so the test fails on the assertions instead of hanging.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:out = []
execute 'edit' fnameescape($CV_DRIVE_FILE)
call add(s:out, 'ready=' . TWaitForServer())
if $CV_DRIVE_CASE !=# 'template'
  call cursor(3, 1)
endif

function! s:menu() abort
  return join(map(complete_info(['items']).items, 'v:val.abbr . "/" . v:val.kind . "/" . get(v:val, "menu", "")'), ',')
endfunction
function! s:has_item(kind_pat) abort
  return pumvisible() && s:menu() =~# a:kind_pat
endfunction
function! s:in_snippet() abort
  return mode() ==# 's' && !empty(vsnip#get_session())
endfunction

if $CV_DRIVE_CASE ==# 'server'
  " Accept the server's always_ff snippet (kind S) from the popup.
  let s:steps = [
        \ [0, {-> feedkeys("i  always_f", 't')}],
        \ [{-> s:has_item('always_ff/S')}, {-> add(s:out, 'menu=' . s:menu())
        \   + [feedkeys(repeat("\<C-n>", index(map(complete_info(['items']).items, 'v:val.kind'), 'S') + 1) . "\<C-y>", 't')]},
        \   "\<BS>f"],
        \ [{-> s:in_snippet()}, {-> add(s:out, 'mode=' . mode()) + [feedkeys("clk_i\<Esc>", 't')]}],
        \ [{-> mode() ==# 'n'}, {-> 0}],
        \ ]
elseif $CV_DRIVE_CASE ==# 'template'
  " A new file: the RTL template is expanded when the file is opened.  Fill
  " description, keep the module name, then interface group and block, one
  " field at a time (the banner of field 3 is re-padded).  Field 3
  " is typed key by key, 100 ms apart: the space after "AXI" sits next to the
  " banner's own space (vim-vsnip patch 0001).
  let s:steps = [
        \ [{-> s:in_snippet()}, {-> add(s:out, 'mode=' . mode()) + [feedkeys("Simple DMA\<Tab>", 't')]}],
        \ [{-> s:in_snippet()}, {-> feedkeys("\<Tab>", 't')}],
        \ ] + map(split('AXI slave', '\zs'), {_, c -> [0, {-> feedkeys(c, 't')}]}) + [
        \ [0, {-> feedkeys("\<Tab>", 't')}],
        \ [{-> s:in_snippet()}, {-> feedkeys("Descriptor fetch\<Esc>", 't')}],
        \ [{-> mode() ==# 'n'}, {-> 0}],
        \ [0, {-> execute('sleep 500m')}],
        \ ]
elseif $CV_DRIVE_CASE ==# 'keys'
  " Our ffar snippet: <C-j> with the popup open, fill fields with <Tab>,
  " then <Tab> on a new line after the snippet (typed as separate steps, as a
  " person would, so vsnip's TextChangedI sees the cursor leave the snippet).
  let s:steps = [
        \ [0, {-> feedkeys("i  ffar", 't')}],
        \ [{-> s:has_item('ffar/S')}, {-> add(s:out, 'menu=' . s:menu()) + [feedkeys("\<C-j>", 't')]},
        \   "\<BS>r"],
        \ [{-> s:in_snippet()}, {-> add(s:out, 'mode=' . mode()) + [feedkeys("clk_i\<Tab>", 't')]}],
        \ [{-> s:in_snippet()}, {-> feedkeys("arst_n\<Tab>", 't')}],
        \ [{-> s:in_snippet()}, {-> feedkeys("cnt_q\<Esc>", 't')}],
        \ [{-> mode() ==# 'n'}, {-> feedkeys("Go", 't')}],
        \ [{-> mode() ==# 'i'}, {-> feedkeys("\<Tab>x\<Esc>", 't')}],
        \ [{-> mode() ==# 'n'}, {-> 0}],
        \ ]
endif

let s:step = 0
let s:waited = 0
let s:retries = []
function! s:tick(timer) abort
  if s:step >= len(s:steps)
    call writefile(s:out + getline(1, '$') + ['retries=' . string(s:retries)], $CV_DRIVE_OUT)
    qall!
  endif
  let [l:Cond, l:Action] = s:steps[s:step][0:1]
  if type(l:Cond) == v:t_func && !l:Cond()
    let s:waited += 100
    if len(s:steps[s:step]) > 2 && s:waited % 3000 == 0
      call add(s:retries, s:step)
      call feedkeys(s:steps[s:step][2], 't')
    endif
    if s:waited < 15000
      return
    endif
    call add(s:out, printf('timeout at step %d (mode=%s menu=%s)', s:step, mode(), s:menu()))
  endif
  call l:Action()
  let s:step += 1
  let s:waited = 0
endfunction
call timer_start(100, function('s:tick'), {'repeat': -1})
" Watchdog: never outlive the test, whatever happens above.
call timer_start(60000, {-> writefile(s:out + ['watchdog: driver stopped'], $CV_DRIVE_OUT) + [execute('qall!')]})
