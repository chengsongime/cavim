" The inactive branches come from the server as ready spans, one per line, and a
" text without conditional directives costs no scan and no wait for the parse.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = tempname()
call mkdir(s:dir, 'p')
let s:text = ['module m;', '`ifdef NOPE', '  wire a;', '', '  wire é; `else wire c;', '`ifndef NOPE wire d; `else wire e; `endif',
      \ '`endif', '`ifdef YES', '  wire f;', '`endif', 'endmodule']
call writefile(s:text, s:dir . '/m.sv')
execute 'edit' fnameescape(s:dir . '/m.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:r = cavim#lsp#execute('lazyverilog.preprocessorView', [cavim#lsp#buffer_uri(), 0, '', 'spans'])
call TEqual(s:r.result, {'spans': [[3, 1, 3, 10], [5, 1, 5, 12], [6, 27, 6, 36], [9, 1, 9, 10]]}, 'spans of the inactive text')

function! s:shown() abort
  return map(filter(prop_list(1, {'end_lnum': -1}), 'v:val.type ==# "CavimInactive"'), '[v:val.lnum, v:val.col, v:val.length]')
endfunction
function! s:wait(want) abort
  for l:i in range(500)
    if s:shown() == a:want | break | endif
    sleep 10m
  endfor
  return s:shown()
endfunction
let s:want = [[3, 1, 9], [5, 1, 11], [6, 27, 9], [9, 1, 9]]
call TEqual(s:wait(s:want), s:want, 'dimmed')
call append(0, '`define YES')
doautocmd TextChanged
let s:want = [[4, 1, 9], [6, 1, 11], [7, 27, 9]]
call TEqual(s:wait(s:want), s:want, 'the branch of a macro that is defined now is not')

silent %delete _
call setline(1, ['module m;', 'endmodule'])
let s:r = cavim#lsp#execute('lazyverilog.preprocessorView', [cavim#lsp#buffer_uri(), 0, '', 'spans'])
call TEqual(s:r.result, {'spans': []}, 'answered from the text alone, right after the edit')
doautocmd TextChanged
call TEqual(s:wait([]), [], 'nothing is dimmed')
call TDone('test_inactive_spans')
