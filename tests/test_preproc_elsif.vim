" Two inactive branches one after the other (`ifdef then `elsif, `elsif then
" `else), indented as in most code: an edit elsewhere in the file is applied,
" one that touches them is still refused.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('preproc_elsif')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'))
let s:uri = cavim#lsp#buffer_uri()
let s:orig = getline(1, '$')

" What replacing text by new (both within one line) says.
function! s:change(lnum, pat, new) abort
  let l:from = match(getline(a:lnum), a:pat)
  let l:to = matchend(getline(a:lnum), a:pat)
  call TTrue(l:from >= 0, 'line ' . a:lnum . ' has ' . a:pat)
  return cavim#preproc#blocked(s:uri, [{'newText': a:new, 'range': {
        \ 'start': {'line': a:lnum - 1, 'character': l:from}, 'end': {'line': a:lnum - 1, 'character': l:to}}}])
endfunction
for [s:l, s:pat, s:new] in [[7, 'clk (clk)', 'clk (clk), .a (a)'], [18, 'r <=', 'r  <='], [22, 'a\[1\]', 'a[4]'],
      \ [29, 'wire three', 'wire four'], [31, 'endmodule', 'endmodule // top']]
  call TEqual(s:change(s:l, s:pat, s:new), '', 'active text of line ' . s:l . ' can change')
endfor
for [s:l, s:pat, s:new, s:at] in [[14, 'r <=', 'r  <=', 13], [15, '^\s*', "  ", 13], [15, 'MODE_B', 'MODE_C', 15],
      \ [15, '^\s*\zs', 'x = 1; ', '1[35]'], [16, '1;', '2;', 15], [24, 'a\[2\]', 'a[4]', 23],
      \ [25, '`else', '`endif', 25], [25, '^\s*\zs', 'x = 1; ', '2[35]'], [26, 'a\[3\]', 'a[4]', 25],
      \ [29, 'wire one', 'wire uno', 29], [29, 'wire two', 'wire duo', 29]]
  call TMatch(s:change(s:l, s:pat, s:new), 'inactive branch at line ' . s:at . ' ', 'inactive text of line ' . s:l . ' cannot')
endfor

" As the user meets it.
call cursor(1, 1)
call search('u_kid')
for s:i in range(100)
  let g:cavim.test_selects = [-1]
  call cavim#codeaction#command(0, line('.'), line('.'))
  if match(g:cavim_last_select, 'AutoInst: expand kid') >= 0 | break | endif
  sleep 100m
endfor
let g:cavim.test_selects = ['AutoInst: expand kid']
call cavim#codeaction#command(0, line('.'), line('.'))
call TMatch(join(getline(1, '$'), "\n"), '\.a *(a),\_s*\.q *(q)', 'AutoInst is applied')
call TEqual(getline(search('^reg'), '$'), s:orig[index(s:orig, 'reg [7:0] r;'):], 'and changes nothing else')
call TDone('test_preproc_elsif')
