" Snippets write register updates as <= #DLY (rule 4).  When the module has no
" DLY, the parameter is added where AutoFF puts it: below a `// Local
" parameters` heading (past its `// ---` rule) when there is one, else right
" after the module header; nothing when DLY is already a parameter or a
" localparam, or the cursor is outside a module.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

function! s:run(lines, lnum, indent) abort
  enew!
  call setline(1, a:lines)
  let l:at = cavim#extras#ensure_dly(a:lnum, a:indent)
  return [l:at, getline(1, '$')]
endfunction

" Non-ANSI Verilog header over several lines: after its closing `);`.
let [s:at, s:t] = s:run(['module dp (', '    clk,', '    q', ');', 'input clk;', '', 'endmodule'], 6, '')
call TEqual(s:at, 4, 'after the multi-line header')
call TEqual(s:t, ['module dp (', '    clk,', '    q', ');', 'parameter DLY = 0.1;', 'input clk;', '', 'endmodule'], 'header: parameter added')

" A `// Local parameters` section (the new-file template's): below its rule.
let [s:at, s:t] = s:run(['module m;', '// ====', '// Local parameters', '// ----', 'localparam W = 8;', '', 'endmodule'], 6, '    ')
call TEqual(s:t[4], '    parameter DLY = 0.1;', 'under the Local parameters heading, past its rule, indented like the snippet')
call TEqual(s:t[5], 'localparam W = 8;', 'existing parameters follow')

" Already there: nothing changes.
for s:decl in ['parameter DLY = 1;', 'localparam DLY = 0.2;', 'parameter real DLY = 0.1;']
  let [s:at, s:t] = s:run(['module m;', s:decl, '', 'endmodule'], 3, '')
  call TEqual([s:at, len(s:t)], [0, 4], 'kept: ' . s:decl)
endfor
let [s:at, s:t] = s:run(['module m #(parameter DLY = 1) (input clk);', '', 'endmodule'], 2, '')
call TEqual([s:at, len(s:t)], [0, 3], 'kept: DLY in the header parameter list')
" A macro of that name does not declare it: #DLY is not #`DLY.
let [s:at, s:t] = s:run(['`define DLY 1', 'module m;', '', 'endmodule'], 3, '')
call TEqual([s:at, s:t], [2, ['`define DLY 1', 'module m;', 'parameter DLY = 0.1;', '', 'endmodule']], '`define DLY: parameter added')

" Another module's DLY does not count; the cursor's module gets its own.
let [s:at, s:t] = s:run(['module a;', 'parameter DLY = 0.1;', 'endmodule', 'module b;', '', 'endmodule'], 5, '')
call TEqual(s:t[4], 'parameter DLY = 0.1;', 'second module gets its own DLY')

" Outside any module: nothing.
let [s:at, s:t] = s:run(['module a;', 'endmodule', '', ''], 3, '')
call TEqual([s:at, len(s:t)], [0, 4], 'outside a module: nothing added')

" ---- the header's end, and what is only a comment ------------------------------------
let s:ports = ['    input  logic clk, rst_n,', '    input  logic [7:0] in_data,', '    output logic [7:0] data']
" [name, lines before the cursor, line the parameter is expected after (0: none)]
let s:cases = [
      \ ['import on its own line', ['module T', '    import pk::*;', '    import pk::a, pk::b;', '('] + s:ports + [');'], 8],
      \ ['import, then #(', ['module T', 'import pk::*;', '#(', '    parameter W = 8', ') ('] + s:ports + [');'], 9],
      \ ['port comments ending in ;', ['module T (', s:ports[0] . ' // clock; main;', '    // the data;'] + s:ports[1:] + [');'], 6],
      \ ['a ; in a block comment and a string', ['module T #(parameter S = ";") (/* a;', '  b; ) */'] + s:ports + [');'], 6],
      \ ['comment after the header', ['module T ('] + s:ports + ['); /* end of ports */'], 5],
      \ ['comment over lines after the header', ['module T ('] + s:ports + ['); /* end', '  of ports */'], 6],
      \ ['DLY in the parameter list', ['module T #(', '    parameter W = 8,', '              DLY = 1', ') ('] + s:ports + [');'], 0],
      \ ['DLY only in comments', ['module T ('] + s:ports + [');', '// parameter DLY = 1;', '/* localparam DLY = 1; */'], 5],
      \ ['heading in a function', ['module T ('] + s:ports + [');', 'function automatic int f(int a);', '    // local params', '    return a;', 'endfunction'], 5],
      \ ['heading in an `ifdef', ['module T ('] + s:ports + [');', '`ifdef SIM', '// Local parameters', 'logic s;', '`endif'], 5],
      \ ['heading inside a statement', ['module T ('] + s:ports + [');', 'localparam', '    // local params', '    A = 1;'], 5],
      \ ['heading in a comment', ['module T ('] + s:ports + [');', '/*', '// Local parameters', '*/'], 5],
      \ ['heading at module level, later', ['module T ('] + s:ports + [');', 'function automatic int f(int a);', '    return a;', 'endfunction : f', '// Local parameters', '// ----'], 10],
      \ ['timeunit first', ['module T ('] + s:ports + [');', '', 'timeunit 1ns;', 'timeprecision 1ps;', 'logic a;'], 8],
      \ ['timeunit in an `ifdef', ['module T ('] + s:ports + [');', '`ifndef FPGA', 'timeunit 1ns / 1ps;', '`endif'], 8],
      \ ['two headers by `ifdef', ['`ifdef A', 'module T ('] + s:ports + [');', '`else', 'module T ('] + s:ports + [');', '`endif'], 13],
      \ ]
for [s:name, s:head, s:want] in s:cases
  let s:all = s:head + ['', 'always @(posedge clk) data <= #DLY in_data;', 'endmodule']
  let [s:at, s:t] = s:run(s:all, len(s:head) + 1, '')
  call TEqual([s:at, s:t], [s:want, s:want ? s:all[: s:want - 1] + ['parameter DLY = 0.1;'] + s:all[s:want :] : s:all], s:name)
  if executable('iverilog')
    let s:f = tempname() . '.sv'
    call writefile(['package pk; localparam a = 1, b = 2; endpackage'] + s:t, s:f)
    let s:out = system('iverilog -g2012 -o /dev/null ' . shellescape(s:f) . ' 2>&1')
    call TEqual(v:shell_error, 0, s:name . ' compiles: ' . s:out)
  endif
endfor

" The cursor on the header's own last line, or before its end: nothing to do,
" and no error (E727 before).
for s:l in [['module m; ', 'endmodule'], ['module m (', 'input a,', '', '); /* x */', 'endmodule']]
  let [s:at, s:t] = s:run(s:l, len(s:l) == 2 ? 1 : 3, '')
  call TEqual([s:at, s:t], [0, s:l], 'cursor in the header: nothing added')
endfor
let [s:at, s:t] = s:run(['module m (', 'input a', '); /* x */', '', 'endmodule'], 4, '')
call TEqual(s:at, 3, 'cursor on the line after the header')
call TDone('test_snippet_dly')
