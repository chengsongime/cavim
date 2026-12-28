" Connect keeps the source output's connection and its loads, and asks
" before it replaces a destination input's connection.
" top.u_core.u_fifo.o_full drives w_full, which core's `assign o_busy =
" w_full;` reads; u_uart.i_hold is tied to 1'b0.  Connecting o_full to
" i_hold through a new port o_fifo_full on core must:
"   - declining the replacement of i_hold's 1'b0: change nothing;
"   - accepting: keep .o_full(w_full), tap it with assign o_fifo_full =
"     w_full, and simulate to o_busy = 0,1 (unchanged) and o_tx = 1,0 (new).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('connect_keep')
let s:files = ['top.sv', 'core.sv', 'fifo.sv', 'uart.sv']
let s:orig = {}
for s:f in s:files
  let s:orig[s:f] = readfile(s:dir . '/' . s:f)
endfor

function! s:wait_modules() abort
  let l:stable = 0
  for l:i in range(200)
    let l:r = cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri(), 'lazy'])
    let l:mods = l:r.ok && type(l:r.result) == v:t_dict ? get(l:r.result, 'modules', {}) : {}
    let l:ok = len(filter(['top', 'core', 'fifo', 'uart'], '!has_key(l:mods, v:val)')) == 0
    let l:stable = l:ok ? l:stable + 1 : 0
    if l:stable >= 5
      return 1
    endif
    sleep 100m
  endfor
  return 0
endfunction

" Simulate tb.sv with the design on disk: iverilog, or VCS where that is.
let s:srcs = 'tb.sv top.sv core.sv fifo.sv uart.sv'
if executable('iverilog') && executable('vvp')
  let s:sim = 'iverilog -g2012 -s tb -o sim.out ' . s:srcs . ' && vvp -n sim.out'
elseif executable('vcs')
  let s:sim = 'vcs -full64 -sverilog -top tb -Mdir=csrc_keep -o simv_keep ' . s:srcs
        \ . ' > vcs_keep.log 2>&1 && ./simv_keep'
else
  let s:sim = ''
endif

function! s:simulate(tag) abort
  if s:sim ==# ''
    call TNote(a:tag . 'simulation SKIPPED (no iverilog or vcs)')
    return []
  endif
  let l:out = system(printf('cd %s && %s 2>&1', shellescape(s:dir), s:sim))
  call TEqual(v:shell_error, 0, a:tag . 'simulates with ' . matchstr(s:sim, '^\S\+') . ' (' . l:out . ')')
  return filter(split(l:out, "\n"), 'v:val =~# "^SIM "')
endfunction

" Before: o_busy follows i_valid, o_tx is 1 (i_hold tied low).
call TEqual(s:simulate('before: '), ['SIM o_busy=0 o_tx=1', 'SIM o_busy=1 o_tx=1'],
      \ 'before: o_busy = 0,1 and o_tx = 1,1')

execute 'edit' s:dir . '/top.sv'
call TTrue(TWaitForServer(), 'server ready')
call TTrue(s:wait_modules(), 'server indexed the fixture')

" Ports picked by name; the names w_fifo_full (net prefix w_ of core) and
" o_fifo_full (core's o_ ports) are recommended, not asked.
let s:selects = ['o_full', 'i_hold']

" ---- declining the replacement of 1'b0 changes nothing ------------------------
call cavim#config_set({'test_selects': copy(s:selects), 'test_confirms': [0],
      \ 'test_inputs': []})
messages clear
call cavim#connect#start('fifo', 'uart')
call TEqual(g:cavim.test_confirms, [], 'decline: the replacement was asked')
call TMatch(get(g:, 'cavim_last_confirm', ''),
      \ "top\\.u_uart\\.i_hold: 1'b0 -> w_fifo_full", 'decline: old and new value shown')
call TMatch(execute('messages'), 'Connect cancelled: existing connections kept, nothing changed', 'decline: told')
silent! wall
for s:f in s:files
  call TEqual(readfile(s:dir . '/' . s:f), s:orig[s:f], 'decline: ' . s:f . ' unchanged')
endfor
call TFalse(&modified, 'decline: top buffer not modified')

" ---- accepting: the old load keeps its driver, the new one gets it ------------
call cavim#config_set({'test_selects': copy(s:selects), 'test_confirms': [1, 1],
      \ 'test_inputs': []})
messages clear
call cavim#connect#start('fifo', 'uart')
call TEqual(g:cavim.test_confirms, [], 'accept: replacement and preview confirmed')
call TMatch(execute('messages'), 'Connect: applied', 'accept: applied')
silent! wall
let s:core = join(readfile(s:dir . '/core.sv'), "\n")
let s:top = join(readfile(s:dir . '/top.sv'), "\n")
call TMatch(s:core, '\.o_full\s*(w_full)', 'fifo output keeps w_full')
call TMatch(s:core, 'assign\s\+o_busy\s*=\s*w_full;', 'the internal load is untouched')
call TMatch(s:core, 'assign o_fifo_full = w_full;', 'the new port taps w_full')
call TMatch(s:core, 'output\s\+logic\s\+o_fifo_full', 'core declares o_fifo_full')
call TMatch(s:top, '\.o_fifo_full\s*(w_fifo_full)', 'top connects u_core')
call TMatch(s:top, '\.i_hold\s*(w_fifo_full)', 'top connects u_uart')
call TEqual(s:simulate('after: '), ['SIM o_busy=0 o_tx=1', 'SIM o_busy=1 o_tx=0'],
      \ 'after: o_busy = 0,1 still, o_tx = 1,0')

" ---- a second driver is refused ------------------------------------------------
" Connecting o_full again (here to i_clk, as the same route is recognised as
" done) through a new port o_fifo2 onto the existing w_fifo_full would drive
" it twice; the server refuses and nothing changes.  Both recommended names
" are taken, so both are asked: keep w_fifo_full, o_fifo2 for core.
let s:before = {}
for s:f in s:files
  let s:before[s:f] = readfile(s:dir . '/' . s:f)
endfor
call cavim#config_set({'test_selects': ['o_full', 'i_clk'], 'test_confirms': [1, 1],
      \ 'test_inputs': ['w_fifo_full', 'o_fifo2']})
messages clear
call cavim#connect#start('fifo', 'uart')
call TMatch(execute('messages'), "already driven by u_core\\.o_fifo_full", 'second driver refused')
call TEqual(g:cavim.test_inputs, [], 'second driver: both taken names asked')
silent! wall
for s:f in s:files
  call TEqual(readfile(s:dir . '/' . s:f), s:before[s:f], 'refused: ' . s:f . ' unchanged')
endfor

call TDone('test_connect_keep')
