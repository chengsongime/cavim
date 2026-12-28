" Fixes on top of Vim's built-in Verilog/SystemVerilog support:
" g:filetype_v, after/syntax/verilog.vim, after/ftplugin/verilog.vim,
" after/indent/*.vim and the patched indent/systemverilog.vim.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('syntax')
call TTrue(&runtimepath =~# 'after', 'after/ on runtimepath')

" Highlight group (after links) at the first match of pat on line lnum.
function! s:hl(lnum, pat) abort
  let l:col = match(getline(a:lnum), a:pat) + 1
  return synIDattr(synIDtrans(synID(a:lnum, l:col, 1)), 'name')
endfunction

" Syntax item name (no links) at the first match of pat on line lnum.
function! s:item(lnum, pat) abort
  let l:col = match(getline(a:lnum), a:pat) + 1
  return synIDattr(synID(a:lnum, l:col, 1), 'name')
endfunction

" ---- *.v detection -------------------------------------------------------------
for s:f in ['defines.v', 'attr.v']
  execute 'edit' fnameescape(s:dir . '/' . s:f)
  call TEqual(&filetype, 'verilog', s:f . ' is verilog (Vim alone: v / coq)')
endfor

" ---- SV syntax in *.v, macros, time literals, escaped identifiers ----------------
execute 'edit' fnameescape(s:dir . '/sv_in_v.v')
call TEqual(&filetype, 'verilog', 'filetype stays verilog')
call TMatch(s:item(2, 'logic'), '^systemverilog', 'SV keyword highlighted in a .v file')
call TEqual(s:item(3, 'ns clk'), 'verilogNumber', 'time literal unit (10ns)')
call TEqual(s:item(4, '1step'), 'verilogNumber', '1step')
call TEqual(s:hl(5, '\$weird') ==# 'Function', 0, 'escaped identifier is not a $task')
call TEqual(s:hl(6, '`uvm_info'), 'PreProc', 'user macro `uvm_info')
call TEqual(s:hl(8, 'class'), 'Statement', 'class keyword')

" ---- matchit pairs in *.v --------------------------------------------------------
call TMatch(b:match_words, 'endclass', 'SV matchit words in a .v file')
call cursor(8, 1)
normal %
call TEqual(line('.'), 14, '% jumps class -> endclass')
call cursor(10, 5)
normal %
call TEqual(line('.'), 12, '% jumps fork -> join_none')
call TEqual(&filetype, 'verilog', 'still verilog after the ftplugin chain')

" ---- indent ------------------------------------------------------------------------
let s:want = ['module m;', '  logic a;', '  always_comb begin', "    a = 1'b0;", '  end', 'endmodule']
execute 'edit' fnameescape(s:dir . '/indent_me.sv')
setlocal shiftwidth=2
normal! gg=G
call TEqual(getline(1, '$'), s:want, 'module body indented like lazyverilog-fmt')
" A file whose comment ends mid-line left the built-in indent's script-wide
" comment counter at 1, and every later indent returned the previous indent.
execute 'edit' fnameescape(s:dir . '/comment_leak.sv')
setlocal shiftwidth=2
normal! gg=G
execute 'edit' fnameescape(s:dir . '/indent_me.sv')
call setline(1, map(getline(1, '$'), 'trim(v:val)'))
normal! gg=G
call TEqual(getline(1, '$'), s:want, 'indent still right after a file with an open comment')

call TDone('test_syntax')
