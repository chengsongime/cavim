" CvUpdate and a port that the module has under `ifdef: what it says of AutoInst is so
" for each way to write the instance, and a port with an escaped name is found.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile

" A project where more.sv has an instance u_a of the module of kid.sv, in the lines a:body.
function! s:open(define, child, body) abort
  silent %bwipeout!
  let l:dir = TCopyFixture('port_ifdef')
  call writefile(a:child, l:dir . '/kid.sv')
  call writefile(['module more (', '  input  logic clk_i,', '  output logic q_o', ');'] + a:body + ['endmodule'], l:dir . '/more.sv')
  call writefile(['kid.sv', 'more.sv'], l:dir . '/design.f')
  call writefile(['[design]', 'vcode = "design.f"', 'define = ' . a:define, '[compilation]', 'background_compilation = false'], l:dir . '/lazyverilog.toml')
  execute 'edit' fnameescape(l:dir . '/more.sv')
  call TTrue(TWaitForServer(), 'server ready')
  for l:i in range(100)
    if !empty(s:autoinst())
      break
    endif
    sleep 100m
  endfor
endfunction

" 'yes' when the server offers AutoInst for u_a, else why not; '' when it does not know
" the module yet.
function! s:autoinst() abort
  call cavim#lsp#wait_parsed(bufnr('%'), 10000)
  let l:at = {'line': search('\<u_a\>', 'nw') - 1, 'character': 4}
  let l:reply = cavim#lsp#rpc('textDocument/codeAction', {'textDocument': {'uri': cavim#lsp#buffer_uri()},
        \ 'range': {'start': l:at, 'end': l:at}, 'context': {'diagnostics': []}}, {'handleError': 0})
  for l:action in get(l:reply, 'result', [])
    if get(l:action, 'title', '') =~# '^AutoInst'
      return get(get(l:action, 'disabled', {}), 'reason', 'yes')
    endif
  endfor
  return ''
endfunction

" What the update says and shows.
function! s:update(module) abort
  messages clear
  let g:cavim_last_confirm_preview = []
  call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1]})
  execute 'CvUpdate' a:module
  return execute('messages') . "\n" . join(g:cavim_last_confirm_preview, "\n")
endfunction

function! s:kid(name, ...) abort
  return get(a:000, 0, []) + ['module ' . a:name . ' (', '  input logic clk_i,', '`ifdef DFT', '  input logic scan_i,', '`endif',
        \ '`ifdef FPGA', '  input logic fclk_i,', '`endif', '  output logic q_o', ');', 'endmodule']
endfunction

" ── AutoInst writes it, or not ───────────────────────────────────────────
let s:front = ['module front (', '`ifdef DFT', '  input logic scan_i,', '`endif', '  output logic q_o', ');', 'endmodule']
for [s:what, s:child, s:module, s:list, s:can] in [
      \ ['a line for each', s:kid('each'), 'each', [' (', '    .clk_i (clk_i), // clock', '    .q_o   (q_o)', '  );'], 1],
      \ ['the ) behind the last one', s:kid('close'), 'close', [' (.clk_i (clk_i),', '    .q_o (q_o));'], 1],
      \ ['two on a line', s:kid('pair'), 'pair', [' (', '    .clk_i (clk_i), .q_o (q_o)', '  );'], 0],
      \ ['a comment before the comma', s:kid('note'), 'note', [' (', '    .clk_i (clk_i) /* a */ ,', '    .q_o (q_o)', '  );'], 0],
      \ ['a macro that the file of the module defines under a condition', s:kid('own', ['`ifdef SCAN', '`define DFT', '`endif']), 'own', [' (', '    .clk_i (clk_i),', '    .q_o (q_o)', '  );'], 0],
      \ ['another port stays', s:kid('stay'), 'stay', [' (', '    .clk_i (clk_i),', '    .fclk_i (clk_i),', '    .q_o (q_o)', '  );'], 0],
      \ ['in front of the first one', s:front, 'front', [' (', '    .q_o (q_o)', '  );'], 1],
      \ ['in front, behind the (', s:front, 'front', [' (.q_o (q_o)', '  );'], 0]]
  call s:open(s:module ==# 'own' ? '["SCAN"]' : '["DFT"]', s:child, ['  ' . s:module . ' u_a' . s:list[0]] + s:list[1:])
  let s:before = getline(1, '$')
  let s:said = s:update(s:module)
  call TMatch(s:said, '\.scan_i is under `ifdef DFT in the module: ' . (s:can ? 'AutoInst (:cvaction) writes it with the `ifdef'
        \ : 'connect it by hand under the same condition'), s:what . ': what to do')
  call TEqual(s:autoinst() ==# 'yes', s:can == 1, s:what . ': AutoInst does it, or not')
  call TEqual(getline(1, '$'), s:before, s:what . ': nothing is written')
endfor

" One that it always defines says nothing at the instance: the port is written.
call s:open('[]', s:kid('own', ['`define DFT']), ['  own u_a (', '    .clk_i (clk_i),', '    .q_o   (q_o)', '  );'])
let s:said = s:update('own')
call TTrue(s:said !~# 'under `ifdef DFT', 'a macro that the file of the module always defines: no advice')
call TEqual(filter(getline(1, '$'), 'v:val =~# "scan_i\\|DFT"'), ['    .scan_i ()'], 'a macro that the file of the module always defines: written')

" ── escaped names ────────────────────────────────────────────────────────
let s:escaped = ['module esc (', '  input logic clk_i,', '`ifdef DFT', '  input logic \scan[0] ,', '  input logic \plain ,', '`endif',
      \ '  output logic q_o', ');', 'endmodule']
let s:list = ['  esc u_a (', '    .clk_i (clk_i),', '    .\scan[0] (clk_i),', '    .plain (clk_i),', '    .q_o (q_o)', '  );']
call s:open('["DFT"]', s:escaped, s:list)
call TMatch(s:update('esc'), 'have all ports', 'escaped, on: both are connected')
call s:open('[]', s:escaped, s:list)
let s:before = getline(1, '$')
call TMatch(s:update('esc'), '\.scan\[0\], \.plain stay: the module has them under `ifdef DFT, ', 'escaped, off: they stay')
call TEqual(getline(1, '$'), s:before, 'escaped, off: nothing is written')
call s:open('[]', s:escaped, s:list[:1] + ['`ifdef DFT'] + s:list[2:3] + ['`endif'] + s:list[4:])
call TMatch(s:update('esc'), 'have all ports', 'escaped, under the `ifdef: nothing to say')

" ── parameters ───────────────────────────────────────────────────────────
let s:par = ['module par #(', '  parameter int A = 1', '`ifdef DFT', '  , parameter int D = 2,', '  parameter type T = logic', '`endif', ') (',
      \ '  input logic clk_i,', '  output logic q_o', ');', 'endmodule']
let s:list = ['  par #(', '    .A (1),', '    .D (3),', '    .T (bit)', '  ) u_a (', '    .clk_i (clk_i),', '    .q_o (q_o)', '  );']
call s:open('[]', s:par, s:list)
let s:before = getline(1, '$')
call TMatch(s:update('par'), '\.D, \.T stay: the module has them under `ifdef DFT, put the value under the same `ifdef by hand', 'parameters, off: they stay')
call TEqual(getline(1, '$'), s:before, 'parameters, off: nothing is written')
call s:open('["DFT"]', s:par, s:list)
call TMatch(s:update('par'), 'have all ports', 'parameters, on: nothing to say')
" The rest of the update is done; a value of no branch goes.
call s:open('[]', s:par, s:list[:3] + ['    , .GONE (4)'] + s:list[4:5] + ['    .old_i (clk_i),'] + s:list[6:])
let s:said = s:update('par')
call TMatch(s:said, '- stale parameter \.GONE', 'parameters: what no branch has')
call TTrue(s:said !~# 'stale parameter \.[DT]\>', 'parameters: the others are not stale')
let s:text = join(getline(1, '$'), "\n")
call TMatch(s:text, '\.D (3),\_s*\.T (bit)', 'parameters: the values are still there')
call TTrue(s:text !~# '\n[^/]*\.\%(GONE\|old_i\)', 'parameters: the stale ones went')

" ── which text is the module's ───────────────────────────────────────────
" The other project in this Vim has the same module with all of these ports; here they
" come from a macro.
call s:open('["DFT"]', s:kid('both'), ['  both u_a (', '    .clk_i (clk_i),', '    .q_o (q_o)', '  );'])
let s:other = bufnr('%')
let s:dir = TCopyFixture('port_ifdef')
call writefile(['`define IN(x) input logic x``_i,', 'module both (', '  input logic clk_i,', '`ifdef DFT', '  `IN(scan)', '`endif', '  output logic q_o', ');', 'endmodule'], s:dir . '/kid.sv')
call writefile(getline(1, '$'), s:dir . '/more.sv')
for s:name in ['design.f', 'lazyverilog.toml']
  call writefile(readfile(expand('%:p:h') . '/' . s:name), s:dir . '/' . s:name)
endfor
execute 'edit' fnameescape(s:dir . '/more.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  if !empty(s:autoinst())
    break
  endif
  sleep 100m
endfor
call TTrue(bufloaded(s:other), 'two projects')
call TMatch(s:update('both'), '\.scan_i may be under `ifdef DFT in the module, from a macro or an `include: connect it by hand', 'the module of this project')

" A prototype is not the module.
let s:lines = ['extern module ext (input logic clk_i, scan_i);', 'module ext (', '  input logic clk_i', '`ifdef DFT', '  , input logic scan_i', '`endif', ');', 'endmodule']
call s:open('["DFT"]', s:lines, ['  ext u_a (', '    .clk_i (clk_i)', '  );'])
call TMatch(s:update('ext'), '\.scan_i is under `ifdef DFT in the module', 'extern module')
call TDone('test_update_ifdef_forms')
