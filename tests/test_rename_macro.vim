" Rename and the bodies of macros: one that names the module, or that the
" module defines for itself, changes, after a question; places left in others
" are asked about, too; Cancel changes nothing; nothing is asked without them.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_macro')
let s:all = ['def.vh', 'CELL.v', 'CHK.v', 'TOP.v']
function! s:text(name) abort
  return join(readfile(s:dir . '/' . a:name), "\n")
endfunction
function! s:texts() abort
  return map(copy(s:all), 's:text(v:val)')
endfunction
" Rename the name at the end of the pattern with these answers; the messages.
function! s:rename(file, pattern, to, answers) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  call TTrue(TWaitForServer(), 'server ready ' . a:file)
  call cursor(1, 1)
  call TTrue(search(a:pattern) > 0, 'found ' . a:pattern)
  messages clear
  let g:cavim_last_confirm = ''
  let g:cavim.test_confirms = copy(a:answers)
  let l:out = execute('LspRename ' . a:to) . execute('messages')
  call TEqual(g:cavim.test_confirms, [], 'every answer was asked for')
  silent wall
  return l:out
endfunction
" No errors, in either configuration.
if !executable('iverilog')
  call TNote('compile checks SKIPPED (no iverilog)')
endif
function! s:compiles(what) abort
  if !executable('iverilog')
    return
  endif
  for l:define in ['', '-DASSERT_ON']
    let l:out = system('cd ' . shellescape(s:dir) . ' && iverilog -g2005 -Wimplicit -tnull ' . l:define . ' -s TOP -s USER -s OTHER -f design.f 2>&1')
    call TEqual([v:shell_error, l:out], [0, ''], a:what . ' compiles ' . l:define)
  endfor
endfunction
let s:before = s:texts()
call s:compiles('the fixture')

" --- the body names the module ---------------------------------------------------
call TMatch(s:rename('CELL.v', '\] \zsd,', 'data', [0]), 'cancelled, nothing was changed', 'port: cancelled')
call TEqual(g:cavim_last_confirm, 'Rename changes 1 macro body (def.vh:6); rename?', 'port: the question')
call TEqual(s:texts(), s:before, 'port: cancel changes nothing')
call s:rename('CELL.v', '\] \zsd,', 'data', [1])
call TEqual(s:text('def.vh'), substitute(s:before[0], '\.d  ', '.data  ', ''), 'port: only the name changes in the body')
call TMatch(s:text('CELL.v'), 'q <= data;', 'port: in the module')
call s:compiles('port')
call s:rename('CELL.v', 'parameter \zsW', 'WIDTH', [1])
call TMatch(s:text('def.vh'), '\.WIDTH   (4) \\', 'parameter: in the body')
call s:compiles('parameter')

" --- the module's own macro ------------------------------------------------------
let s:old = s:text('TOP.v')
let s:other = s:old[stridx(s:old, 'module USER') :]
call s:rename('TOP.v', 'input \zsrstn', 'rst_n', [1])
call TEqual(g:cavim_last_confirm, 'Rename changes 1 macro body (TOP.v:13); rename?', 'own macro: the question')
let s:new = s:text('TOP.v')
call TEqual(count(s:new[: stridx(s:new, 'module USER')], 'rstn'), 0, 'own macro: changed')
call TEqual(s:new[stridx(s:new, 'module USER') :], s:other, 'own macro: the other module stays')
call s:compiles('own macro')

" --- an argument that is a port and a net -------------------------------------------
call s:rename('CHK.v', 'input \zsclk', 'ck', [])
call TMatch(s:text('TOP.v'), "u_c3 (\\.ck (clk), \\.rst(rst)", 'port in an argument: written out')
call TMatch(s:text('TOP.v'), 'u_c4 (\.ck (clk), `PAIR (rst)', 'port in an argument: every call')
call s:compiles('port in an argument')
call s:rename('TOP.v', 'module USER (input \zsclk', 'clock', [])
call TMatch(s:text('TOP.v'), "u_c3 (\\.ck (clock), \\.rst(rst)", 'net in an argument')
call s:compiles('net in an argument')
let s:before = s:texts()
call s:rename('CHK.v', 'input \zsrst', 'reset', [0])
call TEqual(g:cavim_last_confirm, '1 place in a macro (TOP.v:20) must be changed by hand; rename anyway?', 'two connections: the question')
call TEqual(s:texts(), s:before, 'two connections: cancel changes nothing')
call TMatch(s:rename('TOP.v', 'wire \zsen = alt', 'enab', []), 'inactive in the current configuration', 'left out: says why')
call TEqual(s:texts(), s:before, 'left out: nothing changed')

" --- places left in a header's macro ----------------------------------------------
let s:before = s:texts()
call s:rename('TOP.v', 'input \zsen', 'enable', [0])
call TEqual(g:cavim_last_confirm, '1 place in a macro (def.vh:9) must be changed by hand; rename anyway?', 'left: the question')
call TEqual(s:texts(), s:before, 'left: cancel changes nothing')
call s:rename('TOP.v', 'input \zsen', 'enable', [1])
call TMatch(s:text('TOP.v'), 'input enable,', 'left: renamed')
call TTrue(TWaitFor(bufnr('CavimPreview'), 'def\.vh:9: `define ENABLED (en)'), 'left: listed')

" --- nothing in a macro: no question; a function's name inside it -------------------
call s:rename('TOP.v', '^ *\zsplus1 =', 'inc', [])
call TEqual(g:cavim_last_confirm, '', 'function: no question')
call TFalse(s:text('TOP.v') =~# 'plus1', 'function: every use')
call TMatch(s:text('TOP.v'), 'inc\[0\] = 1''b0;', 'function: a bit of the result')
call TDone('test_rename_macro')
