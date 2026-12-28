" WorkspaceEdit application: minimal line replacement and whole-file edits
" with the folds of a source file active (regression: a whole-file format used to take
" ~30 s on a 3400-line file because every line re-triggered 'foldexpr').
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

function! s:check(old, new, label) abort
  enew!
  call setline(1, a:old)
  let l:changed = cavim#lsp#replace_changed_lines(bufnr('%'), a:old, a:new)
  call TEqual(getline(1, '$'), a:new, a:label)
  call TEqual(l:changed, a:old !=# a:new, a:label . ' (return value)')
endfunction

call s:check(['a', 'b', 'c'], ['a', 'b', 'c'], 'no change')
call s:check(['a', 'b', 'c'], ['a', 'X', 'c'], 'replace middle')
call s:check(['a', 'b', 'c'], ['a', 'X', 'Y', 'b', 'c'], 'insert middle')
call s:check(['a', 'b', 'c', 'd'], ['a', 'd'], 'delete middle')
call s:check(['a', 'b'], ['a', 'b', 'c'], 'append at end')
call s:check(['a', 'b', 'c'], ['b', 'c'], 'delete first')
call s:check(['x', 'x', 'x'], ['x', 'x'], 'repeated lines')
call s:check(['a', 'b', 'c'], ['d', 'e'], 'replace all')

" Unchanged head keeps the cursor line content stable.
enew!
call setline(1, ['keep', 'old', 'tail'])
call cursor(1, 1)
call cavim#lsp#replace_changed_lines(bufnr('%'), ['keep', 'old', 'tail'], ['keep', 'new', 'tail'])
call TEqual(line('.'), 1, 'cursor stays on unchanged line')

" Whole-file edit on a big buffer with server-style expr folds.
enew!
let s:n = 3000
let s:old = []
for s:i in range(s:n / 6)
  call extend(s:old, ['always_ff @(posedge clk) begin', 'if (x) begin', 'a<=b;', 'end else begin', 'a<=c;', 'end'])
endfor
call setline(1, s:old)
let s:ranges = []
for s:i in range(0, s:n - 6, 6)
  call add(s:ranges, {'startLine': s:i, 'endLine': s:i + 5})
  call add(s:ranges, {'startLine': s:i + 1, 'endLine': s:i + 2})
endfor
call cavim#fold#setup_window()
call cavim#fold#apply(bufnr('%'), s:ranges)
call TTrue(foldlevel(2) == 2, 'fold levels active')
let s:new = map(copy(s:old), 'substitute(v:val, "<=", " <= ", "")')
let s:edit = {'changes': {cavim#lsp#buffer_uri(): [{'range': {'start': {'line': 0, 'character': 0},
      \ 'end': {'line': s:n, 'character': 0}}, 'newText': join(s:new, "\n") . "\n"}]}}
let s:t = reltime()
call cavim#lsp#apply_text_edits_buf(bufnr('%'), values(s:edit.changes)[0])
let s:ms = float2nr(reltimefloat(reltime(s:t)) * 1000)
call TNote('whole-file edit on ' . s:n . ' lines with folds: ' . s:ms . ' ms')
call TEqual(getline(3), 'a <= b;', 'edit applied')
call TTrue(s:ms < 3000, 'whole-file edit under 3 s (was ~30 s)')
" Vim evaluated the folds of every line for each line it changed back.
call TEqual([foldlevel(2), foldlevel(s:n - 2)], [2, 1], 'folds kept')
silent %s/$/ /
let s:t = reltime()
silent undo
let s:ms = float2nr(reltimefloat(reltime(s:t)) * 1000)
call TNote('undo of ' . s:n . ' changed lines: ' . s:ms . ' ms')
call TTrue(s:ms < 1000, 'undo of a change in every line under 1 s (was 5 s)')

call TDone('test_apply_edit')
