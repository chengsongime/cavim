" <CR> between the brackets of "#()": the ")" goes to the next line, and what is typed
" in front of it stands one level in.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

function! s:type(lines, keys) abort
  enew!
  setlocal filetype=systemverilog shiftwidth=4 expandtab
  call setline(1, a:lines)
  execute 'normal' a:keys
  return getline(1, '$')
endfunction

let s:want = ['module T;', '    FIFO #(', '        .A (1),', '        .B (2)', '    ) U_X (', '        .a (a)', '    );', 'endmodule']
let s:rest = ['        .a (a)', '    );', 'endmodule']
call TEqual(s:type(['module T;', '    FIFO #() U_X ('] + s:rest, "2Gf(a\<CR>.A (1),\<CR>.B (2)\<CR>\<Esc>"), s:want, '<CR> inside #()')
call TEqual(s:type(['module T;', '    FIFO #(.C (3)) U_X ('] + s:rest, "2Gci(\<CR>.A (1),\<CR>.B (2)\<CR>\<Esc>"), s:want, 'ci( and <CR>')
call TEqual(s:type(['module T;', '    FIFO #(', '    ) U_X ('] + s:rest, "2GA\<CR>.A (1),\<CR>.B (2)\<Esc>"), s:want, 'the ) on its line already')
call TEqual(s:type(['module T;', '', 'endmodule'], "2GccFIFO #(\<CR>.A (1),\<CR>.B (2)\<CR>) U_X (\<CR>.a (a)\<CR>);\<Esc>"), s:want, 'all typed')
call TEqual(s:type(['module T;', '    assign a = f(b);', 'endmodule'], "2Gfbi\<CR>\<Esc>A\<CR>\<Esc>")[1:3], ['    assign a = f(', '        b);', ''], 'an argument')
call TEqual(s:type(['module T;', '    FIFO #() U_X ('] + s:rest, "2Gf(a\<CR>\<Esc>")[2], '    ) U_X (', 'nothing typed: the ) stays under its line')

call TDone('test_indent_params')
