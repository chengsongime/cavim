" A line is indented below the line where the statement before it starts, as
" lazyverilog-fmt writes it, however many lines that statement, a list with
" comments in it or a module header took.  Each block below is typed line by
" line, then indented with gg=G as it is and without any indent: always the same
" text.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

function! s:new(modules) abort
  enew!
  setlocal filetype=systemverilog shiftwidth=2 softtabstop=2 expandtab formatoptions-=r formatoptions-=o
  let b:systemverilog_indent_modules = a:modules
endfunction

function! s:check(label, want, ...) abort
  let l:modules = a:0 ? a:1 : 1
  call s:new(l:modules)
  if get(a:, 2, 1)
    call feedkeys('i' . join(map(copy(a:want), 'trim(v:val)'), "\<CR>") . "\<Esc>", 'xt')
    call TEqual(getline(1, '$'), a:want, a:label . ', typed')
  endif
  call setline(1, map(copy(a:want), 'trim(v:val)'))
  normal! gg=G
  call TEqual(getline(1, '$'), a:want, a:label . ', gg=G')
  normal! gg=G
  call TEqual(getline(1, '$'), a:want, a:label . ', gg=G of its own result')
  bwipeout!
endfunction

" --- Statements over several lines -------------------------------------------
call s:check('? and : on lines of their own', [
      \ 'module m;',
      \ '  wire a = b',
      \ '    ? c',
      \ '    : d;',
      \ '  assign e = f',
      \ '    ? (g)',
      \ '    : h ? i',
      \ '    : j;',
      \ '  wire k;',
      \ 'endmodule'])
call s:check('continued assignments', [
      \ 'module m;',
      \ 'wire a;',
      \ 'assign p = x |',
      \ '  (x & 4''h3);',
      \ 'assign q = {4{a}} & b |',
      \ '  {4{c}} & d |  // more',
      \ '  {4{e}} & f;',
      \ 'assign r = s ? t :',
      \ '  u;',
      \ 'assign v = w ? (l) :',
      \ '  ((m) ? n :',
      \ '  o);',
      \ 'assign y = b',
      \ '  && c',
      \ '  && d;',
      \ 'always @(posedge clk or negedge rst) begin',
      \ '  if (!rst)',
      \ '    z <= a +',
      \ '      b;',
      \ '  else if (c &&',
      \ '    d)',
      \ '    z <= f(a,',
      \ '      b);',
      \ '  else begin',
      \ '    z <= c ||',
      \ '      d;',
      \ '    z <= d;',
      \ '  end',
      \ 'end',
      \ 'endmodule'], 0)

" Found on NVDLA: every such statement moved the rest of the file.
let s:text = ['module m;'] + repeat(['assign a = b |', '  c;'], 50) + ['endmodule']
call s:check('fifty continued assignments', s:text, 0, 0)

call s:check('a statement in an if, for, always without begin', [
      \ 'module m;',
      \ '  always_comb',
      \ '    for (int i = 0; i < 4; i++)',
      \ '      if (a[i])',
      \ '        b[i] = c;',
      \ '      else if (d)',
      \ '        b[i] = e +',
      \ '          f;',
      \ '      else',
      \ '        b[i] = 0;',
      \ '  initial',
      \ '    if (a)',
      \ '      if (b) c = 1;',
      \ '      else c = 2;',
      \ '    else',
      \ '    begin',
      \ '      c = 3;',
      \ '    end',
      \ '  wire w;',
      \ 'endmodule'])

call s:check('the end of a function', [
      \ 'package p;',
      \ '  function automatic integer g(input integer a);',
      \ '    return `MAX(foo(a, b, c),',
      \ '      bar(a, b)) + 1;',
      \ '  endfunction',
      \ '  localparam B = 1;',
      \ 'endpackage'])

call s:check('declarations over several lines', [
      \ 'module m;',
      \ '  localparam NEG_INF = 32''h00000001,',
      \ '    // SIG_NAN = 32''h00000100,',
      \ '    POS_INF = 32''h00000080,',
      \ '`ifdef SCOPE',
      \ '    ADDR = 1,',
      \ '`endif',
      \ '    QUT_NAN = 32''h00000200;',
      \ '  // more',
      \ '  wire a,',
      \ '    b;',
      \ '  wire c;',
      \ 'endmodule'])

call s:check('operators at the start of the line', [
      \ 'module m;',
      \ '  always_comb begin',
      \ '    `ASSERT(',
      \ '      x || ((t == w)',
      \ '      && (t == w)',
      \ '      && (i == w',
      \ '        + (i * s))',
      \ '      && (s == w)',
      \ '      && t)',
      \ '    )',
      \ '    a = b',
      \ '      + c',
      \ '      + d;',
      \ '    if (U && r && i',
      \ '      && k[j]',
      \ '      && (int',
      \ '        > (N * X))',
      \ '      && l)',
      \ '      k = 1;',
      \ '    if (U',
      \ '      && k[j])',
      \ '      k = 1;',
      \ '  end',
      \ '  assign d = a[1] | (b',
      \ '    & c)',
      \ '    | e;',
      \ '  wire w;',
      \ 'endmodule'])

call s:check('blocks in a generate', [
      \ 'module m;',
      \ '  if (A) begin : g_a',
      \ '    localparam X = (B && C) ? 0 :',
      \ '      ((D) ? 1 : 2);',
      \ '    wire w = 1;',
      \ '    assign z = w;',
      \ '  end else begin : g_b',
      \ '    assign z = 0;',
      \ '  end',
      \ '  wire q;',
      \ 'endmodule'])

" --- Lists with comments in them ---------------------------------------------
call s:check('comments in a port list', [
      \ 'module a #(',
      \ '  parameter W = 1',
      \ ') (',
      \ '  input  wire a,',
      \ '',
      \ '  // Memory request',
      \ '  output wire b,',
      \ '  output wire c,',
      \ '',
      \ '`ifdef P',
      \ '  // second, with a comma,',
      \ '  output wire d,',
      \ '`endif',
      \ '  VX_mem_bus_if.master mem_bus_if [N],  // third',
      \ '  output wire e',
      \ ');',
      \ '  wire w;',
      \ '  b u_b (',
      \ '    // Clock',
      \ '    .clk(clk),',
      \ '    // Data',
      \ '    .q(q),',
      \ '    .r(r)',
      \ '  );',
      \ '  wire x;',
      \ 'endmodule'])

" --- Labels, headers ---------------------------------------------------------
call s:check('macros as labels, one to a line', [
      \ 'module m;',
      \ '  always_comb',
      \ '    case (op)',
      \ '      `OP_ADD,',
      \ '      `OP_SUB,',
      \ '      `OP_CMP: x = a;',
      \ '      `OP_AND,',
      \ '      `OP_OR: x = b;',
      \ '      default: x = c;',
      \ '    endcase',
      \ 'endmodule'])
call s:check('labels over two lines', [
      \ 'module m;',
      \ '  always_comb begin',
      \ '    case (funct5)',
      \ '      5''b00000, 5''b00001,',
      \ '      5''b00100, 5''b00101: x = a;',
      \ '      5''b01000: x = b;',
      \ '      5''b01001:',
      \ '        x = c;',
      \ '      5''b01010: begin',
      \ '        x = c;',
      \ '      end',
      \ '      default: x = d;',
      \ '    endcase',
      \ '    y = x;',
      \ '  end',
      \ 'endmodule'])

call s:check('import below the module, and a "#(" of its own', [
      \ 'module a',
      \ '  import p::*;',
      \ '#(',
      \ '  parameter W = 1',
      \ ') (',
      \ '  input wire clk,',
      \ '  output wire q',
      \ ');',
      \ '  wire w;',
      \ 'endmodule'])

call s:check('import in the module header', [
      \ 'module m import p::*, q::*;',
      \ '#(',
      \ '  parameter W = 1',
      \ ') (',
      \ '  input wire clk,',
      \ '  input wire reset,',
      \ '  output wire q',
      \ ');',
      \ '  wire a;',
      \ 'endmodule'])

call s:check('") ();"', [
      \ 'interface x_if import p::*; #(',
      \ '  parameter W = 1',
      \ ') ();',
      \ '  logic valid;',
      \ '  typedef struct packed {',
      \ '    logic a;',
      \ '  } t;',
      \ '  modport master (',
      \ '    output valid',
      \ '  );',
      \ 'endinterface',
      \ 'module m #(',
      \ '  parameter W = 1',
      \ ') ();',
      \ '  wire a;',
      \ '  wire b;',
      \ 'endmodule'])

call s:check('a "`define" over several lines is left alone', [
      \ 'module m;',
      \ '  wire a;',
      \ '`define M(a, b) \',
      \ 'if (1) begin \',
      \ 'assign a = b; \',
      \ 'end',
      \ '  wire b;',
      \ 'endmodule'], 1, 0)

" --- Conditional branches ----------------------------------------------------
" An `else goes on from where its `ifdef began, and behind the `endif only the
" last branch counts: each "begin" of the others left a level (NVDLA has
" "always @(reinit) begin" and "initial begin" in the two branches).
call s:check('a begin in each branch', [
      \ 'module m;',
      \ '`ifdef NV_ARCHPRO',
      \ '  always @(reinit) begin',
      \ '`elsif OTHER',
      \ '  always @(other) begin',
      \ '`else',
      \ '  initial begin',
      \ '`endif',
      \ '    a = 0;',
      \ '    if (b) begin',
      \ '`ifdef Q',
      \ '      c = 1;',
      \ '`else',
      \ '      if (c) begin',
      \ '`endif',
      \ '`ifdef R',
      \ '        d = 1;',
      \ '`endif',
      \ '        e = 1;',
      \ '      end',
      \ '    end',
      \ '  end',
      \ '  wire w;',
      \ '`ifdef A x `else y `endif',
      \ '  wire v;',
      \ 'endmodule'])

call s:check('brackets in the branches', [
      \ 'module m;',
      \ '  always @(',
      \ '`ifndef SYNTHESIS',
      \ '    a or',
      \ '`endif',
      \ '    b or c) begin',
      \ '    d = a;',
      \ '  end',
      \ '  b u_b (',
      \ '    .a(a),',
      \ '`ifdef A',
      \ '    .b(b),',
      \ '    .c(f(',
      \ '`else',
      \ '    .c(g(',
      \ '      x,',
      \ '`endif',
      \ '      x)),',
      \ '    .d(d)',
      \ '  );',
      \ '  assign v = a &&',
      \ '    (',
      \ '      b ||',
      \ '      c ||',
      \ '      d',
      \ '    );',
      \ '  wire w;',
      \ 'endmodule'])

" A comment that opens in the first line of the file.
let s:text = ['/*Copyright', '', '  Licensed under the License.', '  You may obtain', '',
      \ '  with a comma,', '  See', '*/', 'module m;', '  wire a;', 'endmodule']
call s:new(1)
call setline(1, s:text)
normal! gg=G
call TEqual(uniq(map(getline(2, 8)->filter('!empty(v:val)'), 'matchstr(v:val, "^ *")')), [''], 'no levels inside a comment')
call TEqual(getline(9, '$'), s:text[8:], 'and none behind it')
bwipeout!

" --- Names that begin with end, begin or join --------------------------------
let s:names = [
      \ 'module m;',
      \ '  join_t sjoin;',
      \ '  always_comb begin',
      \ '    start_addr = base;',
      \ '    end_addr = base + size;',
      \ '    begin_ptr = 1;',
      \ '    done = 1;',
      \ '    if (a)',
      \ '      begin_x = 1;',
      \ '    else',
      \ '    begin',
      \ '      b = 1;',
      \ '    end',
      \ '    case (a)',
      \ '    endcase',
      \ '    endcase_q = 1;',
      \ '  end',
      \ 'endmodule']
call s:check('names that begin with a keyword', s:names)

" With what Vim does between two keys of a user.
call s:new(1)
let s:keys = join(map(copy(s:names), 'trim(v:val)'), "\<CR>")
let s:wait = "\<Cmd>doautocmd <nomodeline> TextChangedI\<CR>"
call feedkeys('i' . substitute(s:keys, '.', '&' . escape(s:wait, '\&'), 'g') . "\<Esc>", 'xt')
call TEqual(getline(1, '$'), s:names, 'names that begin with a keyword, key by key')
call TEqual(exists('#cavim_indent_typed#TextChangedI'), 0, 'nothing is left that runs at each key')
bwipeout!

" The cursor stays behind the character typed, and "end" goes back at once.
call s:new(1)
call setline(1, ['module m;', '  always_comb begin', '    a = 1;'])
let g:t_seen = []
let s:look = s:wait . "\<Cmd>call add(g:t_seen, [getline('.'), col('.')])\<CR>"
call feedkeys('Goend' . s:look . '_' . s:look . 'a' . s:look . "\<Esc>", 'xt')
call TEqual(g:t_seen, [['  end', 6], ['    end_', 9], ['    end_a', 10]], 'the line goes back once it is a name')
setlocal noexpandtab tabstop=4
call feedkeys('oend' . s:look . '_' . s:look . "\<Esc>", 'xt')
call TEqual(g:t_seen[3:], [['  end', 6], ["\tend_", 6]], 'with tabs')
bwipeout!

call TDone()
