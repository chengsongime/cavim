" Loaded by scripts/perf/latency.py: logs when Vim takes each key, the longest
" gaps of a 5 ms timer (a gap = Vim busy, nothing typed gets through) and marks.
let s:keys = []
let s:marks = []
let s:gaps = []
let s:last = 0.0

function! s:now() abort
  return reltimefloat(reltime())
endfunction

function! LatMark(name) abort
  call add(s:marks, [a:name, s:now()])
  call writefile([json_encode(s:marks)], $LAT_OUT . '.marks')
endfunction

function! LatSave() abort
  if !empty($LAT_PROFILE)
    profile stop
  endif
  call writefile([json_encode({'keys': s:keys, 'marks': s:marks, 'gaps': s:gaps,
        \ 'mode': mode(1), 'messages': split(execute('messages'), "\n")})], $LAT_OUT)
endfunction

function! s:ready(t) abort
  let l:s = exists('*cavim#lsp#server') ? cavim#lsp#server() : {}
  if !empty(l:s) && get(l:s, 'ready', 0)
    call timer_stop(a:t)
    call LatMark('ready')
  endif
endfunction

function! s:beat(t) abort
  let l:now = s:now()
  if s:last > 0 && l:now - s:last > 0.016
    call add(s:gaps, [s:last, l:now - s:last])
  endif
  let s:last = l:now
endfunction

augroup latency
  autocmd!
  autocmd KeyInputPre * call add(s:keys, [s:now(), v:char])
augroup END
call LatMark('sourced')
call timer_start(20, function('s:ready'), {'repeat': -1})
call timer_start(5, function('s:beat'), {'repeat': -1})
if !empty($LAT_PROFILE)
  exe 'profile start' $LAT_PROFILE
  profile func *
endif
