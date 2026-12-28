" The syntax selection on a line with Chinese, of a whole module, and back.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore encoding=utf-8
execute 'edit' fnameescape(TCopyFixture('selection') . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#lsp#wait_parsed(bufnr('%'), 5000)
" The text selected after a:grow times \+ and a:shrink times \- at a:pattern.
function! s:select(pattern, grow, shrink) abort
  call cursor(1, 1)
  call search(a:pattern)
  let @z = ''
  call feedkeys(repeat("\\+", a:grow) . repeat("\\-", a:shrink) . '"zy', 'x')
  return @z
endfunction
call TEqual(s:select('d & clk', 1, 0), 'd', 'a name after Chinese')
call TEqual(s:select('d & clk', 2, 0), 'd & clk', 'the expression')
call TEqual(s:select('d & clk', 2, 1), 'd', 'and back')

" Up to the whole module, whose range ends with the line, then back the same way.
let s:steps = []
for s:n in range(1, 12)
  call add(s:steps, s:select('d & clk', s:n, 0))
  if s:steps[-1] =~# '^module' | break | endif
endfor
let s:n = len(s:steps)
call TEqual(split(s:steps[-1], "\n"), getline(1, '$'), 'the whole module')
for s:back in range(1, s:n - 1)
  call TEqual(s:select('d & clk', s:n, s:back), s:steps[s:n - 1 - s:back], 'back ' . s:back)
endfor
call TDone('test_selection')
