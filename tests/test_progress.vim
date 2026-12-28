" What takes longer than a moment says so: :Lint, :CvRescan.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=200

let s:ticks = 0
function! s:tick(...) abort
  let s:ticks += 1
endfunction
" Timers run while it waits, as in cavim#lsp#execute().
function! s:work(ticks) abort
  while s:ticks < a:ticks
    sleep 10m
  endwhile
  return 'done'
endfunction

" Started behind the progress message's timer and as long: it comes after it.
let s:out = execute("let s:got = cavim#ui#with_progress('reading it...', {-> [timer_start(300, function('s:tick')), s:work(1)][1]})")
call TEqual(s:got, 'done', 'the result')
call TMatch(s:out, '\[Cavim\] reading it\.\.\.', 'slow: says what it waits for')

let s:out = execute("let s:got = cavim#ui#with_progress('reading it...', {-> 'soon'})")
call TEqual(s:got, 'soon', 'the result of a quick one')
let s:out .= execute("call timer_start(350, function('s:tick')) | call s:work(2)")
call TEqual(stridx(s:out, 'reading it'), -1, 'quick: says nothing, nor later')

try
  call cavim#ui#with_progress('reading it...', {-> execute('throw "failed"')})
  call TTrue(0, 'an error passes')
catch /failed/
  call TTrue(1, 'an error passes')
endtry
let s:out = execute("call timer_start(350, function('s:tick')) | call s:work(3)")
call TEqual(stridx(s:out, 'reading it'), -1, 'and stops the message')

" The commands use it.
let s:dir = TCopyFixture('lint_nowarn')
execute 'edit' fnameescape(s:dir . '/m_top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:msgs = []
function! cavim#ui#with_progress(msg, Work) abort
  call add(s:msgs, a:msg)
  return a:Work()
endfunction
CvRescan
Lint
call TEqual(s:msgs, ['Rescan: reading the project again...', 'Lint: checking the file in its design...'], 'commands')
call TMatch(execute('messages'), 'Rescan requested', ':CvRescan is done')
call TDone('test_progress')
