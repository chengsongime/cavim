" What :Connect and C in :Interface write for a port that is only
" there inside `ifdef stands inside the same `ifdef on every level, so the
" design compiles with the macro and without it.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('connect_ifdef')
let s:files = {}
for s:f in ['leaf', 'sink', 'top']
  let s:files[s:f] = readfile(s:dir . '/' . s:f . '.sv')
endfor
let s:tools = filter({'iverilog': 'iverilog -g2012 -Wall %s -s %s -o /dev/null ',
      \ 'slang': 'slang %s --top %s '}, 'executable(v:key)')
if empty(s:tools)
  call TNote('compile checks SKIPPED (no iverilog, no slang)')
endif

function! s:run(command, config) abort
  call cavim#config_set(extend({'test_confirms': [], 'test_selects': [], 'test_inputs': []}, a:config))
  let g:cavim_last_confirm_preview = []
  messages clear
  execute a:command
  let s:preview = join(g:cavim_last_confirm_preview, "\n")
  return execute('messages')
endfunction

" With each macro and without it: no error, and nothing implicit.
function! s:compile(tag, top) abort
  silent! wall
  for [l:tool, l:command] in items(s:tools)
    for l:d in ['-DPERF -DDBG', '-DPERF', '-DDBG', '']
      let l:out = systemlist('cd ' . shellescape(s:dir) . ' && ' . printf(l:command, l:d, a:top) . 'leaf.sv sink.sv top.sv')
      call TEqual(filter(l:out, 'v:val =~# "error:\\|implicit\\|expects"'), [], a:tag . ': ' . l:tool . ' compiles with "' . l:d . '"')
    endfor
  endfor
endfunction

function! s:undo(tag) abort
  call s:run('ConnectUndo', {'test_confirms': [1]})
  silent wall
  for [l:f, l:lines] in items(s:files)
    call TEqual(readfile(s:dir . '/' . l:f . '.sv'), l:lines, a:tag . ': ' . l:f . '.sv undone')
  endfor
endfunction

function! s:module(name) abort
  let l:at = search('^module ' . a:name . '\>', 'nw')
  return getline(l:at, l:at + index(getline(l:at, '$'), 'endmodule'))
endfunction

execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
call s:compile('fixture', 'TOP')
call s:compile('fixture', 'PAIR')

" ── a route with a new port, to an input that has a connection ───────────
call s:run('Connect TOP.U_MID.U_LEAF.perf_hits TOP.U_SINK.hits', {'test_confirms': [1, 1]})
call TMatch(s:preview, 'Everything new stands inside `ifdef PERF', 'route: preview says it')
call TMatch(s:preview, '\[WARN\] TOP\.U_SINK\.hits is driven only inside `ifdef PERF; otherwise it keeps idle', 'route: what stays')
let s:port = matchstr(join(s:module('MID'), "\n"), 'output logic \[3:0\] \zs\k\+')
let s:wire = matchstr(join(s:module('TOP'), "\n"), '\[3:0\] \zs\k\+\ze;')
call TTrue(!empty(s:port) && !empty(s:wire), 'route: port and net')
call TEqual(s:module('MID'), [
      \ 'module MID (',
      \ '`ifdef PERF',
      \ '    output logic [3:0] ' . s:port . ',',
      \ '`endif',
      \ '    input  wire clk,',
      \ '    output wire busy',
      \ ');',
      \ '    LEAF U_LEAF (',
      \ '`ifdef PERF',
      \ '        .perf_hits (' . s:port . '),',
      \ '`endif',
      \ '        .clk (clk),',
      \ '        .busy (busy)',
      \ '    );',
      \ 'endmodule'], 'route: text of MID')
call TEqual(s:module('TOP'), [
      \ 'module TOP (',
      \ '    input  wire       clk,',
      \ '    input  wire [3:0] idle,',
      \ '    output wire       busy',
      \ ');',
      \ '`ifdef PERF',
      \ '    logic [3:0] ' . s:wire . ';',
      \ '`endif',
      \ '    MID U_MID (',
      \ '`ifdef PERF',
      \ '        .' . s:port . ' (' . s:wire . '),',
      \ '`endif',
      \ '        .clk (clk),',
      \ '        .busy (busy)',
      \ '    );',
      \ '    SINK U_SINK (',
      \ '        .clk (clk),',
      \ '`ifdef PERF',
      \ '        .hits (' . s:wire . ')',
      \ '`else',
      \ '        .hits (idle) // without PERF',
      \ '`endif',
      \ '    );',
      \ 'endmodule'], 'route: text of TOP')
call s:compile('route', 'TOP')
call s:undo('route')

" ── + New port on the destination ────────────────────────────────────────
call s:run('Connect TOP.U_MID.U_LEAF.perf_hits SINK', {'test_selects': ['+ New port'], 'test_inputs': ['leaf_hits'], 'test_confirms': [1, 1]})
let s:text = join(getbufline(bufnr(s:dir . '/sink.sv'), 1, '$'), "\n")
call TMatch(s:text, '^module SINK (\n`ifdef PERF\n    input logic \[3:0\] leaf_hits,\n`endif\n    input wire       clk,\n', 'new port: inside `ifdef')
call s:compile('new port', 'TOP')
call s:undo('new port')

" ── ends inside different `ifdef ─────────────────────────────────────────
let s:out = s:run('Connect TOP.U_MID.U_LEAF.perf_hits TOP.U_SINK.dbg_hits', {'test_confirms': [1, 1]})
call TMatch(s:out, 'perf_hits is only there inside `ifdef PERF, TOP\.U_SINK\.dbg_hits only inside `ifdef DBG: different `ifdef', 'different: reason')
call TEqual(getline(1, '$'), s:files.top, 'different: nothing written')

" ── C in :Interface ──────────────────────────────────────────────────────
function! s:row(side, port) abort
  let l:rows = get(getbufvar(cavim#ui#find_buffer('CavimInterface'), 'cavim_interface', {}), 'row_data', [])
  return 1 + index(map(copy(l:rows), 'get(v:val, "' . a:side . '_port", "")'), a:port)
endfunction
call TTrue(search('^module PAIR\>', 'cw') > 0, 'PAIR is there')
call s:run('Interface U_LEAF U_SINK', {})
call TTrue(s:row('inst1', 'perf_hits') > 0 && s:row('inst2', 'hits') > 0, 'C: rows are there')
let s:out = s:run('call cavim#interface#connect_from_view()', {'test_inputs': [string(s:row('inst1', 'perf_hits')), string(s:row('inst2', 'hits')), 'w_hits']})
call TMatch(s:out, 'U_SINK\.hits is driven only inside `ifdef PERF', 'C: said')
execute bufwinnr(bufnr(s:dir . '/top.sv')) . 'wincmd w'
call TEqual(s:module('PAIR'), [
      \ 'module PAIR (input wire clk, output wire busy);',
      \ '`ifdef PERF',
      \ '    logic [3:0] w_hits;',
      \ '`endif',
      \ '    LEAF U_LEAF (',
      \ '`ifdef PERF',
      \ '        .perf_hits(w_hits),',
      \ '`endif',
      \ '        .clk (clk), .busy (busy));',
      \ '    SINK U_SINK (',
      \ '`ifdef PERF',
      \ '        .hits(w_hits),',
      \ '`endif',
      \ '        .clk (clk));',
      \ 'endmodule'], 'C: text')
call s:compile('C', 'PAIR')
call TDone('test_connect_ifdef')
