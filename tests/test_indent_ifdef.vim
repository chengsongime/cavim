" `ifdef / `ifndef / `elsif / `else / `endif in port lists, instance
" connections and statement code (indent/systemverilog.vim, also used for
" *.v through after/indent/verilog.vim).  The fixtures are laid out at
" lazyverilog-fmt's levels: directives in column 0, the code around them at
" its own level, ");" back at the level of the line with its "(".
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('indent_ifdef')

for s:f in ['ports.sv', 'inst.sv', 'ports_v.v', 'headers.sv']
  execute 'edit' fnameescape(s:dir . '/' . s:f)
  setlocal shiftwidth=2 expandtab
  call TEqual(&indentexpr, 'SystemVerilogIndent()', s:f . ': patched SV indent')
  call TEqual(&filetype, s:f =~# '\.v$' ? 'verilog' : 'systemverilog', s:f . ': filetype')
  let s:want = getline(1, '$')
  call setline(1, map(copy(s:want), 'trim(v:val)'))
  let v:errmsg = ''
  normal! gg=G
  call TEqual(getline(1, '$'), s:want, s:f . ': gg=G gives the lazyverilog-fmt levels')
  call TEqual(v:errmsg, '', s:f . ': no error from the indent expression')
  " Already-right code stays put (= on a line must not drift).
  normal! gg=G
  call TEqual(getline(1, '$'), s:want, s:f . ': gg=G is stable')
endfor

" ---- typing ------------------------------------------------------------------
" Directives jump to column 0 as typed; the next port / connection / statement
" stays at the level of the code before the directive.
enew!
setfiletype systemverilog
setlocal shiftwidth=2 expandtab
call feedkeys("imodule t (\<CR>input logic a,\<CR>`ifdef X\<CR>input logic x,\<CR>`endif\<CR>"
      \ . "input logic b\<CR>);\<CR>sub u (\<CR>.a(a),\<CR>`ifdef X\<CR>.x(x),\<CR>`else\<CR>"
      \ . ".x(1'b0),\<CR>`endif\<CR>.b(b)\<CR>);\<CR>always_comb begin\<CR>y = 0;\<CR>"
      \ . "`ifdef X\<CR>y = x;\<CR>`endif\<CR>end\<CR>endmodule\<Esc>", 'xt')
call TEqual(getline(1, '$'), [
      \ 'module t (',
      \ '  input logic a,',
      \ '`ifdef X',
      \ '  input logic x,',
      \ '`endif',
      \ '  input logic b',
      \ ');',
      \ '  sub u (',
      \ '    .a(a),',
      \ '`ifdef X',
      \ '    .x(x),',
      \ '`else',
      \ "    .x(1'b0),",
      \ '`endif',
      \ '    .b(b)',
      \ '  );',
      \ '  always_comb begin',
      \ '    y = 0;',
      \ '`ifdef X',
      \ '    y = x;',
      \ '`endif',
      \ '  end',
      \ 'endmodule'], 'typed port list, instance and block with directives')
bwipeout!

call TDone('test_indent_ifdef')
