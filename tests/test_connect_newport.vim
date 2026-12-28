" :Connect across a level that needs a new pass-through port:
" top.u_core.u_fifo.o_full -> top.u_uart.i_hold, new output o_fifo_full on
" core, with the middle file core.sv not loaded and loaded.  Both connect
" completely and the design compiles.  A server that drops a previewed edit
" leaves the project unchanged and the user is told.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('connect_newport')
let s:orig = {}
for s:f in ['top.sv', 'core.sv', 'fifo.sv', 'uart.sv']
  let s:orig[s:f] = readfile(s:dir . '/' . s:f)
endfor

" Wait until the server's Connect data lists every module of the fixture,
" core has none of the ports in a:000 (files restored on disk are re-indexed
" a moment later; until then the old index answers), and that holds for five
" polls in a row (during the re-index modules are briefly missing).
function! s:wait_modules(...) abort
  let l:absent = a:000
  let l:stable = 0
  for l:i in range(200)
    let l:r = cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri(), 'lazy'])
    let l:mods = l:r.ok && type(l:r.result) == v:t_dict ? get(l:r.result, 'modules', {}) : {}
    let l:ok = len(filter(['top', 'core', 'fifo', 'uart'], '!has_key(l:mods, v:val)')) == 0
    if l:ok && !empty(l:absent)
      let l:ports = map(copy(get(l:mods.core, 'ports', [])), 'v:val.name')
      let l:ok = len(filter(copy(l:absent), 'index(l:ports, v:val) >= 0')) == 0
    endif
    let l:stable = l:ok ? l:stable + 1 : 0
    if l:stable >= 5
      return 1
    endif
    sleep 100m
  endfor
  return 0
endfunction

" iverilog, or VCS where there is no iverilog; neither: not compiled.
let s:srcs = 'top.sv core.sv fifo.sv uart.sv'
if executable('iverilog')
  let s:compiler = 'iverilog -g2012 -s top -o /dev/null ' . s:srcs
elseif executable('vcs')
  let s:obj = tempname()
  let s:compiler = printf('vcs -full64 -sverilog -top top -Mdir=%s -o %s %s',
        \ shellescape(s:obj . '.csrc'), shellescape(s:obj . '.simv'), s:srcs)
else
  let s:compiler = ''
endif

function! s:restore() abort
  for l:f in keys(s:orig)
    call writefile(s:orig[l:f], s:dir . '/' . l:f)
  endfor
  silent! %bwipeout!
endfunction

" Connect o_full -> i_hold through a new port on core, with core.sv either
" not loaded or loaded in a hidden buffer.  Both must connect completely
" (the server used to drop core's port declaration when core.sv was closed).
function! s:connect(state) abort
  let l:tag = a:state . ': '
  if a:state ==# 'loaded'
    execute 'edit' s:dir . '/core.sv'
  endif
  execute 'edit' s:dir . '/top.sv'
  call TTrue(TWaitForServer(), l:tag . 'server ready')
  call TTrue(s:wait_modules('o_fifo_full'), l:tag . 'server indexed the fixture')
  if a:state ==# 'loaded'
    call TTrue(bufloaded(s:dir . '/core.sv'), l:tag . 'core.sv loaded before Connect')
  else
    call TEqual(bufnr(s:dir . '/core.sv'), -1, l:tag . 'core.sv not loaded before Connect')
  endif

  " Ports by name; w_fifo_full and o_fifo_full are recommended.
  call cavim#config_set({'test_selects': ['o_full', 'i_hold'], 'test_confirms': [1, 1],
        \ 'test_inputs': []})
  messages clear
  call cavim#connect#start('fifo', 'uart')
  call TEqual(g:cavim.test_inputs, [], l:tag . 'all scripted inputs consumed')
  call TEqual(g:cavim.test_confirms, [], l:tag . 'preview confirmed')
  call TMatch(execute('messages'), 'Connect: applied', l:tag . 'applied')

  " Save the top buffer too, then compile what is on disk.
  silent! wall
  let l:core = join(readfile(s:dir . '/core.sv'), "\n")
  let l:top = join(readfile(s:dir . '/top.sv'), "\n")
  call TMatch(l:core, 'output\s\+logic\s\+o_fifo_full', l:tag . 'core.sv declares the new port')
  " The fifo output keeps w_full (and core's o_busy); the port taps it.
  call TMatch(l:core, '\.o_full\s*(w_full)', l:tag . 'fifo output keeps its connection')
  call TMatch(l:core, 'assign o_fifo_full = w_full;', l:tag . 'fifo output routed to the port')
  call TMatch(l:top, '\.o_fifo_full\s*(w_fifo_full)', l:tag . 'top connects u_core')
  call TMatch(l:top, '\.i_hold\s*(w_fifo_full)', l:tag . 'top connects u_uart')
  call TMatch(l:top, 'logic\s\+w_fifo_full\s*;', l:tag . 'top declares the wire')
  if s:compiler ==# ''
    call TNote(l:tag . 'compile check SKIPPED (no iverilog or vcs)')
  else
    let l:out = system(printf('cd %s && %s 2>&1', shellescape(s:dir), s:compiler))
    call TEqual(v:shell_error, 0, l:tag . 'design compiles with '
          \ . matchstr(s:compiler, '^\S\+') . ' (' . l:out . ')')
  endif
endfunction

call s:connect('not loaded')
call s:restore()
call s:connect('loaded')
call s:restore()

" ---- server drops a promised edit: the client refuses ------------------------
" Simulate a server whose connectApply misses the module-header edit that the
" preview listed, whatever state the files are in.
execute 'edit' s:dir . '/top.sv'
call TTrue(s:wait_modules('o_fifo_full'), 'server re-indexed the restored fixture')
function! s:execute_dropping(cmd, args) abort
  let l:res = call('cavim#lsp#execute', [a:cmd, a:args])
  if a:cmd ==# 'lazyverilog.connectApply' && l:res.ok && type(l:res.result) == v:t_dict
    for [l:uri, l:edits] in items(get(l:res.result, 'changes', {}))
      call filter(l:edits, 'get(v:val, "newText", "") !~# "output"')
    endfor
  endif
  return l:res
endfunction
let g:Cavim_connect_execute = function('s:execute_dropping')
call cavim#config_set({'test_selects': ['o_full', 'i_hold'], 'test_confirms': [1, 1],
      \ 'test_inputs': []})
messages clear
call cavim#connect#start('fifo', 'uart')
unlet g:Cavim_connect_execute
call TMatch(execute('messages'), 'Connect: .*not applied', 'dropped edit: refused with a message')
for s:f in keys(s:orig)
  call TEqual(readfile(s:dir . '/' . s:f), s:orig[s:f], 'dropped edit: ' . s:f . ' unchanged on disk')
endfor
call TEqual(getline(1, '$'), s:orig['top.sv'], 'dropped edit: top buffer unchanged')
call TFalse(&modified, 'dropped edit: top buffer not modified')

call TDone('test_connect_newport')
