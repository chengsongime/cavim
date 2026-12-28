" What :ExportGroup and :ConnectGroup write for a port that is only
" there inside `ifdef stands inside the same `ifdef, so the design compiles
" with the macro and without it.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('group_ifdef')
let s:files = {}
for s:f in ['leaf', 'sink', 'top']
  let s:files[s:f] = readfile(s:dir . '/' . s:f . '.sv')
endfor

function! s:in(module) abort
  call cursor(1, 1)
  call TTrue(search('^module ' . a:module . '\>', 'cW') > 0, a:module . ' is there')
endfunction

function! s:run(command, confirms, ...) abort
  call cavim#config_set({'test_confirms': copy(a:confirms), 'test_selects': a:0 ? copy(a:1) : []})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute a:command
  let s:preview = join(g:cavim_last_confirm_preview, "\n")
  return execute('messages')
endfunction

" With the macro and without it: no error, and nothing implicit.
function! s:compile(tag, top) abort
  silent! wall
  if executable('iverilog')
    for l:d in ['-DPERF', '']
      let l:out = systemlist('cd ' . shellescape(s:dir) . ' && iverilog -g2012 -Wall ' . l:d . ' -s ' . a:top . ' -o /dev/null leaf.sv sink.sv top.sv')
      call TEqual(filter(l:out, 'v:val =~# "error\\|implicit\\|expects"'), [], a:tag . ': compiles' . (empty(l:d) ? ' without PERF' : ' with PERF'))
    endfor
  endif
endfunction

function! s:undo(tag) abort
  call s:run('ConnectUndo', [1])
  silent wall
  for [l:f, l:lines] in items(s:files)
    call TEqual(readfile(s:dir . '/' . l:f . '.sv'), l:lines, a:tag . ': ' . l:f . '.sv undone')
  endfor
endfunction

function! s:module(name) abort
  let l:at = search('^module ' . a:name . '\>', 'nw')
  return getline(l:at, l:at + index(getline(l:at, '$'), 'endmodule'))
endfunction

if !executable('iverilog')
  call TNote('compile checks SKIPPED (no iverilog)')
endif
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')

" ── exported: port, tap of a declared net, new connection ────────────────
call s:in('MID')
call s:run('ExportGroup U_LEAF.perf xq', [1])
call TMatch(s:preview, 'perf_hits -> xq_hits .*inside `ifdef PERF', 'export: preview says it')
call TEqual(s:module('MID'), [
      \ 'module MID (',
      \ '`ifdef PERF',
      \ '    output wire [3:0] xq_hits,',
      \ '    output wire xq_miss,',
      \ '`endif',
      \ '    output wire xq_any,',
      \ '    input  wire clk,',
      \ '    output wire busy',
      \ ');',
      \ '`ifdef PERF',
      \ '    wire [3:0] hits;',
      \ '`endif',
      \ '',
      \ '    LEAF U_LEAF (',
      \ '`ifdef PERF',
      \ '        .perf_miss (xq_miss),',
      \ '`endif',
      \ '        .perf_any (xq_any),',
      \ '        .clk (clk),',
      \ '`ifdef PERF',
      \ '        .perf_hits (hits),',
      \ '`endif',
      \ '        .busy (busy)',
      \ '    );',
      \ '',
      \ '`ifdef PERF',
      \ '    assign xq_hits = hits;',
      \ '`endif',
      \ 'endmodule'], 'export: text')
call s:compile('export', 'TOP')
call s:undo('export')

" ── across levels: the wire of the common parent, too ────────────────────
call s:in('TOP')
call s:run('ConnectGroup U_MID.U_LEAF.perf U_SINK.perf pq', [1])
call TMatch(s:preview, 'perf_hits is driven only inside `ifdef PERF', 'route: input without a driver is said')
call TEqual(s:module('TOP'), [
      \ 'module TOP (',
      \ '    input  wire clk,',
      \ '    output wire busy',
      \ ');',
      \ '    wire pq_any;',
      \ '`ifdef PERF',
      \ '    wire [3:0] pq_hits;',
      \ '    wire pq_miss;',
      \ '`endif',
      \ '',
      \ '    MID U_MID (',
      \ '`ifdef PERF',
      \ '        .pq_hits (pq_hits),',
      \ '        .pq_miss (pq_miss),',
      \ '`endif',
      \ '        .pq_any (pq_any),',
      \ '        .clk (clk), .busy (busy));',
      \ '    SINK U_SINK (',
      \ '`ifdef PERF',
      \ '        .perf_hits (pq_hits),',
      \ '        .perf_miss (pq_miss),',
      \ '`endif',
      \ '        .perf_any (pq_any),',
      \ '        .clk (clk));',
      \ 'endmodule'], 'route: text')
call s:compile('route', 'TOP')
call s:undo('route')

" ── two children of one module, one with an empty port list ──────────────
call s:in('SAME')
call s:run('ConnectGroup U_LEAF.perf U_EMPTY.perf eq', [1])
call s:compile('same', 'SAME')
call s:undo('same')
call s:in('SAME')
call s:run('ConnectGroup U_LEAF.perf U_EMPTY.perf eq', [2, 1], [3, 0])
call TEqual(s:module('SAME'), [
      \ 'module SAME (input wire clk);',
      \ '`ifdef PERF',
      \ '    wire [3:0] eq_hits;',
      \ '    wire eq_miss;',
      \ '`endif',
      \ '',
      \ '    LEAF U_LEAF (',
      \ '`ifdef PERF',
      \ '        .perf_hits (eq_hits),',
      \ '        .perf_miss (eq_miss),',
      \ '`endif',
      \ '        .clk (clk));',
      \ '    SINK U_EMPTY (',
      \ '`ifdef PERF',
      \ '        .perf_hits(eq_hits),',
      \ '        .perf_miss(eq_miss)',
      \ '`endif',
      \ '    );',
      \ 'endmodule'], 'same: nothing but conditional ones, no comma left')
call s:compile('same, conditional only', 'SAME')
call s:undo('same, conditional only')

" ── what cannot be written ───────────────────────────────────────────────
call s:in('OPEN')
call TMatch(s:run('ConnectGroup U_LEAF.perf U_SINK.perf oq', [1]), 'nothing changed', 'open: refused')
call TMatch(s:preview, '\.perf_hits() stands outside `ifdef PERF, delete it first', 'open: reason')
call s:in('MID')
call TMatch(s:run('ExportGroup U_LEAF.own xq', [1]), 'nothing changed', 'own macro: refused')
call TMatch(s:preview, 'exists only inside `ifdef OWN, which does not hold in the file of MID', 'own macro: reason')
call TEqual(getline(1, '$'), s:files.top, 'nothing written')
call TDone('test_group_ifdef')
