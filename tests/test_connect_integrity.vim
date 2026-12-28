" Connection integrity: fifo.o_level[3:0] in
" top.u_core.u_fifo (also read inside core: o_hi = w_level[2]) to
" uart.i_thresh[3:0] in top.u_sys.u_uart (tied to 4'd0), up through core and
" down through sys.  Checked with the middle files not loaded and loaded:
" declarations and widths, the driver and the old load, the feedthrough,
" simulation (o_hi stays 0,1; o_tx goes 0,0 -> 0,1), applying again,
" cancelling and :ConnectUndo.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore

let s:srcs = 'tb.sv top.sv core.sv sys.sv fifo.sv uart.sv'
if executable('iverilog') && executable('vvp')
  let s:sim = 'iverilog -g2012 -s tb -o sim.out ' . s:srcs . ' && vvp -n sim.out'
elseif executable('vcs')
  let s:sim = 'vcs -full64 -sverilog -top tb -Mdir=csrc_int -o simv_int ' . s:srcs
        \ . ' > vcs_int.log 2>&1 && ./simv_int'
else
  let s:sim = ''
endif
let s:files = ['top.sv', 'core.sv', 'sys.sv', 'fifo.sv', 'uart.sv']
" Recommended names would be w_fifo_level, o_fifo_level, i_fifo_level;
" the preview's e renames them to w_lvl, o_level and i_thresh.
let s:renames = ['w_lvl', 'o_level', 'i_thresh']

function! s:simulate(dir, tag) abort
  if s:sim ==# ''
    call TNote(a:tag . 'simulation SKIPPED (no iverilog or vcs)')
    return []
  endif
  silent! wall
  let l:out = system(printf('cd %s && %s 2>&1', shellescape(a:dir), s:sim))
  call TEqual(v:shell_error, 0, a:tag . 'simulates with ' . matchstr(s:sim, '^\S\+') . ' (' . l:out . ')')
  return filter(split(l:out, "\n"), 'v:val =~# "^SIM "')
endfunction

function! s:text(dir, f) abort
  let l:bnr = bufnr(a:dir . '/' . a:f)
  return join(l:bnr > 0 && bufloaded(l:bnr) ? getbufline(l:bnr, 1, '$') : readfile(a:dir . '/' . a:f), "\n")
endfunction

function! s:count(str, pat) abort
  return len(split(a:str, a:pat, 1)) - 1
endfunction

function! s:connect(confirms, inputs) abort
  call cavim#config_set({'test_selects': ['o_level', 'i_thresh'], 'test_confirms': copy(a:confirms),
        \ 'test_inputs': copy(a:inputs)})
  messages clear
  call cavim#connect#start('fifo', 'uart')
  return execute('messages')
endfunction

function! s:check(dir, tag) abort
  let l:top = s:text(a:dir, 'top.sv')
  let l:core = s:text(a:dir, 'core.sv')
  let l:sys = s:text(a:dir, 'sys.sv')
  call TEqual(s:count(l:top, 'logic \[3:0\] w_lvl;'), 1, a:tag . 'wire declared once at top, 4 bits')
  call TTrue(match(l:top, '\<w_lvl\>') == matchend(l:top, 'logic \[3:0\] \zew_lvl;'),
        \ a:tag . 'wire declared before its first use (else VCS takes it for an implicit 1-bit net)')
  call TMatch(l:top, '\.o_level\s*(w_lvl)', a:tag . 'top connects u_core.o_level')
  call TMatch(l:top, '\.i_thresh\s*(w_lvl)', a:tag . 'top connects u_sys.i_thresh')
  call TEqual(s:count(l:core, 'output\s\+logic\s\+\[3:0\]\s\+o_level\>'), 1, a:tag . 'core: one 4-bit output o_level')
  call TMatch(l:core, '\.o_level\s*(w_level)', a:tag . 'core: fifo keeps driving w_level')
  call TMatch(l:core, 'assign o_hi = w_level\[2\];', a:tag . 'core: the old load is untouched')
  call TEqual(s:count(l:core, 'assign o_level = w_level;'), 1, a:tag . 'core: one tap drives the new port')
  call TEqual(s:count(l:sys, 'input\s\+logic\s\+\[3:0\]\s\+i_thresh\>'), 1, a:tag . 'sys: one 4-bit input i_thresh')
  call TMatch(l:sys, '\.i_thresh\s*(i_thresh)', a:tag . 'sys: feeds uart through')
  call TTrue(l:sys !~# "4'd0", a:tag . "sys: the old 4'd0 is replaced")
  call TEqual(s:simulate(a:dir, a:tag), ['SIM o_hi=0 o_tx=0', 'SIM o_hi=1 o_tx=1'],
        \ a:tag . 'o_hi stays 0,1 and o_tx becomes 0,1')
endfunction

for s:loaded in [0, 1]
  let s:tag = s:loaded ? 'loaded: ' : 'not loaded: '
  let s:dir = TCopyFixture('connect_integrity')
  let s:orig = {}
  for s:f in s:files
    let s:orig[s:f] = readfile(s:dir . '/' . s:f)
  endfor
  silent! %bwipeout!
  if s:loaded
    for s:f in ['core.sv', 'sys.sv']
      execute 'badd' fnameescape(s:dir . '/' . s:f)
      call bufload(bufnr(s:dir . '/' . s:f))
    endfor
  endif
  execute 'edit' s:dir . '/top.sv'
  call TTrue(TWaitForServer(), s:tag . 'server ready')
  for s:i in range(200)
    let s:r = cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri(), 'lazy'])
    let s:mods = s:r.ok && type(s:r.result) == v:t_dict ? get(s:r.result, 'modules', {}) : {}
    if len(filter(['top', 'core', 'sys', 'fifo', 'uart'], 'has_key(s:mods, v:val)')) == 5
      break
    endif
    sleep 100m
  endfor
  call TEqual(s:simulate(s:dir, s:tag . 'before: '), ['SIM o_hi=0 o_tx=0', 'SIM o_hi=1 o_tx=0'],
        \ s:tag . 'before: o_hi 0,1 and o_tx 0,0')

  " Cancel at the replacement of 4'd0: nothing changes.
  call s:connect([0], [])
  silent! wall
  for s:f in s:files
    call TEqual(readfile(s:dir . '/' . s:f), s:orig[s:f], s:tag . 'cancel: ' . s:f . ' unchanged')
  endfor

  " Apply.
  " Replace 4'd0, Edit names, replace again, Apply.
  call TMatch(s:connect([1, 2, 1, 1], s:renames), 'Connect: applied', s:tag . 'applied')
  call TEqual(g:cavim.test_inputs, [], s:tag . 'renamed')
  call s:check(s:dir, s:tag)

  " Again: the names typed for this route come back; nothing doubles, the
  " design still works.
  call TMatch(s:connect([1, 1], []), 'Connect: already connected that way; nothing to change',
        \ s:tag . 'again: recognised as done')
  call TEqual(g:cavim.test_confirms, [1, 1], s:tag . 'again: nothing asked')
  call s:check(s:dir, s:tag . 'again: ')

  " Undo: the applied Connect (the repeat changed nothing).
  call cavim#config_set({'test_confirms': [1]})
  ConnectUndo
  silent! wall
  for s:f in s:files
    call TEqual(readfile(s:dir . '/' . s:f), s:orig[s:f], s:tag . 'undo: ' . s:f . ' back')
  endfor
  call TEqual(s:simulate(s:dir, s:tag . 'undo: '), ['SIM o_hi=0 o_tx=0', 'SIM o_hi=1 o_tx=0'],
        \ s:tag . 'undo: simulation as before')
endfor

call TDone('test_connect_integrity')
