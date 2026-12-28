" Timing of the blocking (synchronous) features on a real project.
" Driven by scripts/perf/run-perf.sh; environment:
"   PERF_TOP   top-level file to open      PERF_BIG  large file for format/fold
"   PERF_OUT   result file
execute 'source' fnameescape(g:cv_root . '/tests/lib.vim')
let s:out = []
function! s:ms(t0) abort
  return float2nr(reltimefloat(reltime(a:t0)) * 1000)
endfunction
function! s:log(k, v) abort
  call add(s:out, printf('%-28s %s', a:k, a:v))
  call writefile(s:out, $PERF_OUT)
endfunction
function! s:rss() abort
  let l:srv = cavim#lsp#server()
  let l:pid = job_info(l:srv.job).process
  let l:st = readfile('/proc/' . l:pid . '/status')
  return join(map(filter(l:st, 'v:val =~# "^Vm\\(HWM\\|RSS\\)"'), 'substitute(v:val, "\\s\\+", " ", "g")'), ', ')
endfunction
function! s:depth(n) abort
  let l:d = 0
  for l:c in get(a:n, 'children', [])
    let l:d = max([l:d, s:depth(l:c)])
  endfor
  return l:d + 1
endfunction
function! s:count(n) abort
  let l:c = 1
  for l:k in get(a:n, 'children', [])
    let l:c += s:count(l:k)
  endfor
  return l:c
endfunction

let s:t = reltime()
execute 'edit' fnameescape($PERF_TOP)
call TWaitForServer(60000)
call s:log('server ready (ms)', s:ms(s:t))

" index readiness: rtlTree stops growing
let s:t = reltime()
let s:prev = -1
let s:stable = 0
while s:ms(s:t) < 180000
  let s:r = cavim#lsp#execute('lazyverilog.rtlTree', [cavim#lsp#buffer_uri()])
  let s:n = s:r.ok && type(s:r.result) == v:t_dict ? s:count(s:r.result) : 0
  if s:n == s:prev && s:n > 1
    let s:stable += 1
    if s:stable >= 4 | break | endif
  else
    let s:stable = 0
  endif
  let s:prev = s:n
  sleep 500m
endwhile
call s:log('index settled (ms)', s:ms(s:t) - 2000)
call s:log('rtltree nodes / depth', s:n . ' / ' . s:depth(s:r.result))

let s:t = reltime()
let s:r = cavim#lsp#execute('lazyverilog.rtlTree', [cavim#lsp#buffer_uri()])
call s:log('rtlTree request (ms)', s:ms(s:t))
let s:t = reltime()
RtlTree
call s:log(':RtlTree incl. render (ms)', s:ms(s:t))
call cavim#tree#close()

let s:t = reltime()
call cavim#lint#run(0)
call s:log(':Lint top (ms)', s:ms(s:t))
call s:log('  lint items', len(getqflist()))

let g:cavim.test_confirms = [1]
let s:t = reltime()
LintAll
call s:log(':LintAll (ms)', s:ms(s:t))
call s:log('  lintall items', len(getqflist()))
only

let s:t = reltime()
execute 'edit' fnameescape($PERF_BIG)
call s:log('open big file (ms)', s:ms(s:t) . '  lines=' . line('$'))
sleep 1
let s:t = reltime()
let s:nf = cavim#fold#refresh(bufnr('%'))
call s:log('fold refresh big (ms)', s:ms(s:t) . '  ranges=' . s:nf)
let s:t = reltime()
let s:changed = cavim#format('full', 1, line('$'))
call s:log(':Format big (ms)', s:ms(s:t) . '  changed=' . s:changed)
let s:t = reltime()
call cavim#format('full', 1, line('$'))
call s:log(':Format big again (ms)', s:ms(s:t))
call cursor(line('$') / 2, 1)
let s:t = reltime()
normal! o// x
call cavim#fold#refresh(bufnr('%'))
call s:log('edit + fold refresh (ms)', s:ms(s:t))
call s:log('server memory', s:rss())
qall!
