" A port that only some `ifdef branches have, behind `.*` (VeeR EL2: hresp of
" el2_veer_wrapper is a signal in the AXI build and a port in the AHB build).
" Rename wrote `.new(hresp), .*` where this build has no such port.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_ifdef_port')
function! s:text(name) abort
  return join(readfile(s:dir . '/' . a:name), "\n")
endfunction
function! s:rename(file, pattern, to) abort
  execute 'edit' fnameescape(s:dir . '/' . a:file)
  call TTrue(TWaitForServer(), 'server ready ' . a:file)
  call cursor(1, 1)
  call TTrue(search(a:pattern) > 0, 'found ' . a:pattern)
  messages clear
  let l:out = execute('LspRename ' . a:to)
  " The server's notice is a notification: it can arrive after the edit.
  for l:i in range(100)
    if execute('messages') =~# 'Rename: \d' | break | endif
    sleep 50m
  endfor
  let l:out .= execute('messages')
  silent wall
  return l:out
endfunction
function! s:compiles(label) abort
  if !executable('iverilog')
    call TNote('compile SKIPPED (no iverilog)')
    return
  endif
  for l:define in ['', '-DAHB']
    for l:top in ['tb', 'tb_line']
      let l:out = system('cd ' . shellescape(s:dir) . ' && iverilog -g2012 -Wall ' . l:define . ' -s ' . l:top . ' -o /dev/null -f design.f 2>&1')
      call TEqual([v:shell_error, l:out], [0, ''], a:label . ': ' . l:top . ' compiles ' . l:define)
    endfor
  endfor
endfunction
call s:compiles('as it was')

" A signal here, a port in the build with AHB.
let s:out = s:rename('wrap.sv', '^logic \zshresp', 'answer')
call TMatch(s:text('tb.sv'), "    \\.clk (clk),\n`ifdef AHB\n    \\.answer(hresp),\n`endif\n    \\.\\*\n", 'signal: named in the same `ifdef')
call TMatch(s:text('tb.sv'), "u_wrap (\\.clk(clk),\n`ifdef AHB\n    \\.answer(hresp),\n`endif\n    \\.\\*);", 'signal: `.*` in the middle of a line')
call TMatch(s:text('wrap.sv'), 'input  logic       answer,', 'signal: the port of the other build follows')
call TMatch(s:out, 'Rename: 2 `\.\*` got an explicit connection', 'signal: said so')
call s:compiles('signal')

" A port here, a signal in the other build.
call s:rename('wrap.sv', 'input  logic       \zsawready', 'aw_ok')
call TMatch(s:text('tb.sv'), "`ifndef AHB\n    \\.aw_ok(awready),\n`endif\n    \\.\\*\n", 'port: named in the same `ifdef')
call s:compiles('port')

" The net outside, where the child is without the port.
call s:rename('tb.sv', '^logic \zshwrite', 'wr')
call TMatch(s:text('tb.sv'), "`ifdef AHB\n    \\.hwrite(wr),\n`endif\n", 'net: named in the same `ifdef')
call s:compiles('net')
call TDone('test_rename_ifdef_port')
