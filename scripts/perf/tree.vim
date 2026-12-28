" Isolate the tree measurement from lint, formatting and full-tree counting.
execute 'source' fnameescape(g:cv_root . '/tests/lib.vim')
function! s:log(label, value) abort
  call writefile([a:label . ' ' . a:value], $PERF_OUT, 'a')
endfunction
function! s:elapsed(start) abort
  return printf('%.1f ms', reltimefloat(reltime(a:start)) * 1000)
endfunction
function! s:mem(pid) abort
  return join(filter(readfile('/proc/' . a:pid . '/status'), 'v:val =~# "^Vm\\(HWM\\|RSS\\)"'))
endfunction
execute 'edit' fnameescape($PERF_TOP)
if !TWaitForServer(60000) | cquit | endif
sleep 2500m
let s:args = [cavim#lsp#buffer_uri()]
if empty($PERF_LEGACY)
  let s:args += cavim#tree#view_args({})
endif
let s:t = reltime()
let s:r = cavim#lsp#execute('lazyverilog.rtlTree', s:args)
call s:log('request', s:elapsed(s:t))
if !s:r.ok || type(s:r.result) != v:t_dict | cquit | endif
unlet s:r
let s:pid = job_info(cavim#lsp#server().job).process
call s:log('server', s:mem(s:pid))
call s:log('vim before', s:mem(getpid()))
let s:t = reltime()
RtlTree
call s:log('open including request', s:elapsed(s:t))
let s:b = cavim#ui#find_buffer('CavimRtlTree')
if s:b < 0 | cquit | endif
call s:log('header', getbufline(s:b,1)[0])
call s:log('rows', getbufinfo(s:b)[0].linecount - 3)
call s:log('vim after', s:mem(getpid()))
let s:t = reltime()
call cavim#tree#refresh()
call s:log('refresh', s:elapsed(s:t))
call win_gotoid(cavim#ui#window_for_buffer(s:b))
let s:idx = match(getline(5,'$'), '\[+\d\+\]')
if s:idx >= 0
  call cursor(s:idx + 5, 1)
  let s:t = reltime()
  call cavim#tree#more()
  call s:log('expand one branch', s:elapsed(s:t))
  call s:log('rows after expansion', line('$') - 3)
endif
if !empty(v:errmsg) | call s:log('error', v:errmsg) | cquit | endif
qall!
