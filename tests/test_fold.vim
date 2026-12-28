" Server-driven folding: the folds of textDocument/foldingRange, refreshed
" after edits, user fold state kept, no 'foldexpr' active while editing.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('autoff')
execute 'edit' s:dir . '/m_top.sv'
" Until the server answers, no line has a level but the window is set up.
call TEqual([&l:foldmethod, &l:foldlevel], ['manual', 99], 'window set up before the first reply')
call TEqual(foldlevel(3), 0, 'no fold before the first reply')
call TTrue(TWaitForServer(), 'server ready')
" The folds of a buffer that is opened arrive by themselves.
let s:t = reltime()
while !exists('b:cavim_fold_tick') && reltimefloat(reltime(s:t)) < 20
  sleep 20m
endwhile

call TEqual(&l:foldmethod, 'manual', 'Vim keeps the folds itself while the text changes')
call TEqual(&l:foldexpr, 'b:cavim_fold_levels[v:lnum]', 'foldexpr is ours')
call TEqual(&l:foldlevel, 99, 'starts fully open')
call TTrue(exists('#cavim_fold_' . bufnr('%') . '#TextChanged'), 'refresh autocmd installed')

" Folds arrive with LspAttached; make sure (the attach may race the test).
call TTrue(cavim#fold#refresh(bufnr('%')) > 0, 'server returned folding ranges')
let s:ff = search('^always_ff', 'n')
let s:if = search('if (!i_rst_n)', 'n')
call TTrue(foldlevel(s:ff) >= 1, 'always_ff starts a fold')
call TTrue(foldlevel(s:if + 1) > foldlevel(s:ff), 'if-branch body is nested deeper')
call TEqual(foldclosed(s:ff), -1, 'fold open initially')

" zM closes everything into the module fold; foldlevel=1 keeps the module
" open and closes the always_ff block as one fold.
normal! zM
call TEqual(foldclosed(s:ff), 1, 'zM closes up to the module fold')
setlocal foldlevel=1
call TEqual(foldclosed(s:ff), s:ff, 'foldlevel=1: always_ff is one closed fold')
call TTrue(foldclosedend(s:ff) >= search('^end$', 'n') - 1, 'fold covers the block')
setlocal foldlevel=99

" Pure level computation: siblings stay separate folds.
call TEqual(cavim#fold#levels([{'startLine': 0, 'endLine': 2}, {'startLine': 3, 'endLine': 5}], 6),
      \ [0, '>1', 1, 1, '>1', 1, 1], 'adjacent siblings are separate folds')
call TEqual(cavim#fold#levels([{'startLine': 0, 'endLine': 4}, {'startLine': 1, 'endLine': 2}], 5),
      \ [0, '>1', '>2', 2, 1, 1], 'nested range')

" Edit above the block, refresh, folds follow; a closed fold stays closed.
execute s:ff . 'foldclose'
call append(0, ['// header 1', '// header 2', '// header 3'])
call TTrue(cavim#fold#refresh(bufnr('%')) > 0, 'refresh after edit')
let s:ff2 = search('^always_ff', 'n')
call TEqual(s:ff2, s:ff + 3, 'block moved down by 3 lines')
call TEqual(foldclosed(s:ff2), s:ff2, 'closed fold still closed and at the new place')

" A second window has the folds at once.
split
call TEqual(foldlevel(s:ff2 + 1), 3, 'folds in a second window')
close

" After an edit the folds follow without anybody waiting for the server, and
" the levels Vim guessed for the new lines in between are replaced.
let s:end = search('^endmodule', 'n')
call append(s:end - 1, ['always_comb begin', '  o_x = 0;', 'end'])
let s:tick = b:cavim_fold_tick
call cavim#fold#schedule(bufnr('%'))
let s:t = reltime()
while b:cavim_fold_tick != b:changedtick && reltimefloat(reltime(s:t)) < 20
  sleep 20m
endwhile
call TEqual(b:cavim_fold_tick, b:changedtick, 'new folds after an edit')
call TEqual(foldlevel(s:end + 1), 2, 'new block is a fold')
execute s:end . 'foldclose'
call TEqual([foldclosed(s:end + 1), foldclosedend(s:end + 1)], [s:end, s:end + 2], 'the new block, and only it, closes')
call TEqual(foldclosed(s:ff2), s:ff2, 'the other closed fold stayed closed')

" An edit that moves no fold leaves them as the user has them.
call setline(1, '// header changed')
execute s:end . 'foldopen'
call TTrue(cavim#fold#refresh(bufnr('%')) > 0, 'refresh without a change of levels')
call TEqual([foldclosed(s:end), foldclosed(s:ff2)], [-1, s:ff2], 'open and closed folds kept')

let &undolevels = &undolevels      " the undo below is for the next change only
" A block that is no longer one loses its fold, also where no other moved.
execute s:end . ',' . (s:end + 2) . 'substitute/begin\|^end$//'
call TTrue(cavim#fold#refresh(bufnr('%')) > 0, 'refresh after removing a block')
call TEqual(foldlevel(s:end + 1), 1, 'the fold of the removed block is gone')
undo
call TTrue(cavim#fold#refresh(bufnr('%')) > 0, 'refresh after the undo')
call TEqual(foldlevel(s:end + 1), 2, 'and back after the undo')
call TEqual(foldclosed(s:ff2), s:ff2, 'the closed fold is still closed')
" Deleted by hand (zE) or with folding switched off: the next refresh repairs it.
normal! zE
setlocal nofoldenable
call TTrue(cavim#fold#refresh(bufnr('%')) > 0, 'refresh with nofoldenable')
call TEqual(&l:foldenable, 0, 'nofoldenable kept')
setlocal foldenable
call TEqual(foldlevel(s:end + 1), 2, 'folds are back')

" A modeline (or anything set after the file type) wins.
call writefile(['module ml;', 'endmodule', '// vim: foldmethod=marker'], s:dir . '/ml.sv')
execute 'edit' s:dir . '/ml.sv'
call TTrue(cavim#fold#refresh(bufnr('%')) >= 0, 'folds of a file with a modeline')
call TEqual(&l:foldmethod, 'marker', 'the modeline is kept')

" folding = 0 leaves the window alone.
call cavim#config_set({'folding': 0})
new
setfiletype systemverilog
call TEqual([&l:foldmethod, &l:foldexpr, &l:foldlevel], [&g:foldmethod, &g:foldexpr, &g:foldlevel], 'folding=0: options untouched')

call TDone('test_fold')
