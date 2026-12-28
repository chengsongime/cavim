" :Connect inside a module that is itself in a generate loop.  The
" edit is one of that module's text, so all its instances get the wiring; an
" end in a generate block of its own, or outside the loop, is not offered.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('connect_cores')
let s:names = ['leaf', 'wrap', 'core', 'top']
let s:orig = {}
for s:f in s:names
  let s:orig[s:f] = readfile(s:dir . '/' . s:f . '.sv')
endfor
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  call cavim#index#invalidate()
  if len(get(cavim#index#get(cavim#lsp#buffer_uri(), []), 'instances', [])) == 11
    break
  endif
  sleep 100m
endfor

function! s:run(command, selects, confirms) abort
  call cavim#config_set({'test_selects': copy(a:selects), 'test_confirms': copy(a:confirms), 'test_inputs': []})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute a:command
  let s:preview = join(g:cavim_last_confirm_preview, "\n")
  return execute('messages')
endfunction

function! s:check(tag) abort
  silent! wall
  call TEqual(readfile(s:dir . '/wrap.sv'), [
        \ 'module wrap (',
        \ '    input logic clk,',
        \ '    output logic [7:0] src_data',
        \ ');',
        \ '    src u_src (.clk (clk),',
        \ '        .o_data(src_data));',
        \ 'endmodule'], a:tag . ': port of wrap')
  call TEqual(readfile(s:dir . '/core.sv'), [
        \ 'module core (',
        \ '    input logic clk',
        \ ');',
        \ '    logic [7:0] src_data;',
        \ '    wrap u_wrap (.clk (clk),',
        \ '        .src_data(src_data));',
        \ '    dst u_dst (.clk (clk),',
        \ '        .i_data(src_data));',
        \ '    if (1) begin : g_more',
        \ '        dst u_more (.clk (clk));',
        \ '    end',
        \ 'endmodule'], a:tag . ': wire of core')
  call TEqual(readfile(s:dir . '/top.sv'), s:orig.top, a:tag . ': top is left alone')
  if executable('iverilog')
    let l:out = systemlist('cd ' . shellescape(s:dir) . ' && iverilog -g2012 -Wall -s top -o /dev/null leaf.sv wrap.sv core.sv top.sv')
    call TEqual(filter(l:out, 'v:val =~# "error\\|implicit"'), [], a:tag . ': compiles')
  endif
  call s:run('ConnectUndo', [], [1])
  silent! wall
  for l:f in s:names
    call TEqual(readfile(s:dir . '/' . l:f . '.sv'), s:orig[l:f], a:tag . ': ' . l:f . '.sv undone')
  endfor
endfunction

if !executable('iverilog')
  call TNote('compile checks SKIPPED (no iverilog)')
endif

" ── module names: the second core's src, then its only possible dst ──────
let s:msg = s:run('Connect src dst', [1, 'o_data', 'i_data'], [1])
call TMatch(s:msg, 'destination top\.g_cores\[1\]\.u_core\.u_dst (the only dst instance that can be connected, 3 other(s) cannot)', 'names: destination')
call TMatch(s:preview, 'All 2 instance(s) of core get this wiring: top\.g_cores\[0\]\.u_core, top\.g_cores\[1\]\.u_core', 'names: preview says who gets it')
call TTrue(s:preview !~# 'off the route', 'names: the other core is wired, too')
call s:check('names')

" ── the path of the elaborated design ────────────────────────────────────
call s:run('Connect top.g_cores[0].u_core.u_wrap.u_src.o_data top.g_cores[0].u_core.u_dst.i_data', [], [1])
call s:check('path')

" ── what has no parent with plain instances only ─────────────────────────
for [s:from, s:to] in [['src', 'stat'], ['top.g_cores[0].u_core.u_wrap.u_src.o_data', 'top.g_cores[0].u_core.g_more.u_more.i_data'],
      \ ['top.g_cores[0].u_core.u_wrap.u_src.o_data', 'top.g_cores[1].u_core.u_dst.i_data']]
  call TMatch(s:run('Connect ' . s:from . ' ' . s:to, ['unused'], []), 'is generated or arrayed', s:from . ' ' . s:to . ': refused')
  call TEqual(g:cavim.test_selects, ['unused'], s:from . ' ' . s:to . ': before any menu')
endfor
call TEqual(getline(1, '$'), s:orig.top, 'nothing changed')
call TDone('test_connect_cores')
