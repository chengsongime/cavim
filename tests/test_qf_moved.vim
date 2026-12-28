" The findings of a list follow the edits of their files, also those that are
" not in the list at the moment (Q-moved): behind a filter, or still to come.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = tempname() . '/moved'
call mkdir(s:dir, 'p')
execute 'cd' fnameescape(s:dir)
let s:a = s:dir . '/m_a.sv'
let s:b = s:dir . '/m_b.sv'
let s:c = s:dir . '/m_c.sv'
let s:n = 9000

" Line n of a file says n; m_b.sv has one error, on its last line but one.
function! s:text(n) abort
  return map(range(1, a:n), '"wire w" . v:val . ";"')
endfunction
function! s:table() abort
  return {'kinds': [['E', '[x] error', 'x', []], ['W', '[style] blank', 'style', []]], 'files': [
        \ [s:a, [0, 1], [2, 18], map(range(1, 20), '[v:val, 1, v:val == 13 || v:val == 17 ? 0 : 1]')],
        \ [s:b, [0, 1], [1, s:n - 1], map(range(1, s:n), '[v:val, 1, v:val == s:n - 1 ? 0 : 1]')],
        \ [s:c, [0, 1], [1, 19], map(range(1, 20), '[v:val, 1, v:val == 5 ? 0 : 1]')]]}
endfunction
" The entries whose line does not say the number they were found at.
function! s:off(items, first) abort
  let l:off = []
  for l:i in range(len(a:items))
    let l:item = a:items[l:i]
    if getbufline(l:item.bufnr, l:item.lnum) !=# ['wire w' . a:first[l:i] . ';']
      call add(l:off, [fnamemodify(bufname(l:item.bufnr), ':t'), l:item.lnum, a:first[l:i]])
    endif
  endfor
  return l:off
endfunction
function! s:key(key, ...) abort
  let g:cavim.test_selects = copy(a:000)
  copen
  execute 'normal' a:key
  wincmd p
endfunction
let s:errors = [13, 17, s:n - 1, 5]
let s:every = range(1, 20) + range(1, s:n) + range(1, 20)

for s:f in [[s:a, 20], [s:b, s:n], [s:c, 20]]
  call writefile(s:text(s:f[1]), s:f[0])
endfor
set hidden
silent execute 'edit' s:b
silent execute 'edit' s:a

" An edit, then a filter and back.  m_c.sv is opened after the check.
call cavim#lint#show('Cavim Lint', s:table(), 1)
call append(0, ['// a', '// b', '// c'])
call setbufline(s:b, 100, ['// x', 'wire w100;', 'wire w101;'])
call appendbufline(s:b, 102, 'wire w102;')
silent execute 'edit' s:c
call append(2, '// d')
silent execute 'buffer' bufnr(s:a)
call s:key('e', 1)
call TEqual(g:cavim_last_select, ['All', 'Error (4)', 'Warning (9036)'], 'choices')
call TEqual(map(getqflist(), 'v:val.lnum'), [16, 20, s:n, 6], 'the errors where they are now')
call TEqual(s:off(getqflist(), s:errors), [], 'on their lines')
call s:key('F')
call cavim#qf#finish()
let s:off = s:off(getqflist(), s:every)
call TEqual(s:off, [], 'all of them again')
" Edited while filtered, undone, and a line gone.
call s:key('e', 1)
execute "normal! ggO// e\<Esc>"
call s:key('F')
call cavim#qf#finish()
call TEqual(s:off(getqflist()[:19], s:every), [], 'an edit behind a filter')
silent undo
call s:key('e', 1)
call TEqual(s:off(getqflist(), s:errors), [], 'after an undo')
silent! edit!
call s:key('F')
call cavim#qf#finish()
call TEqual(s:off(getqflist()[:19], s:every), [], 'after the changes were thrown away')
silent 13delete _
call s:key('e', 1)
call TEqual(map(getqflist(), 'v:val.lnum'), [13, 16, s:n, 6], 'the place of a line that is gone')
call s:key('<CR>')
call TTrue(line('.') >= 1, 'no error')

" Rows that come after the edit.
silent! edit!
silent execute 'buffer' bufnr(s:b)
silent! edit!
call cavim#lint#show('Cavim Lint', s:table(), 1)
call TTrue(getqflist({'size': 0}).size < s:n, 'the rest is on its way')
call append(0, ['// a', '// b', '// c'])
call cavim#qf#finish()
silent execute 'buffer' bufnr(s:c)
silent! edit!
call TEqual(s:off(getqflist(), s:every), [], 'rows that came after the edit')

" No row twice: a filter whose list is whole while rows of the last one are
" still to come.
for s:way in range(2)
  call cavim#lint#show('Cavim Lint', s:table(), 1)
  call s:key('e', 1)
  copen
  call cursor(3, 1)  " the late one
  normal F
  wincmd p
  call TTrue(getqflist({'size': 0}).size >= s:n, 'down to the late row at once')
  if s:way | sleep 200m | else | call cavim#qf#finish() | endif
  call TEqual(getqflist({'size': 0}).size, len(s:every), 'each row once')
endfor

" A report of an EDA tool has no table.  m_c.sv is not loaded at first.
silent execute 'bwipeout!' bufnr(s:a) bufnr(s:b) bufnr(s:c)
silent execute 'edit' s:b
silent execute 'edit' s:a
let s:items = []
for [s:f, s:rows] in [[s:a, range(1, 20)], [s:b, range(1, 60)], [s:c, range(1, 20)]]
  let s:items += map(copy(s:rows), '{"filename": s:f, "lnum": v:val, "type": v:val % 5 ? "W" : "E", "text": "[" . (v:val % 2 ? "odd" : "even") . "] x"}')
endfor
let s:every = range(1, 20) + range(1, 60) + range(1, 20)
let s:errors = filter(copy(s:every), '!(v:val % 5)')
call setqflist([], ' ', cavim#qf#report('VCS', 'VCS run 1', s:items))
call append(0, ['// a', '// b'])
call s:key('e', 1)
call TFalse(bufloaded(s:c), 'm_c.sv is not loaded')
call TEqual(s:off(getqflist()[:15], s:errors), [], 'EDA report: the errors')
call append(6, '// c')
call setbufline(s:b, 30, ['// x', 'wire w30;', 'wire w31;'])
call appendbufline(s:b, 32, 'wire w32;')
silent execute 'edit' s:c
call append(3, ['// d', '// e'])
silent execute 'buffer' bufnr(s:a)
call s:key('F')
call TEqual(s:off(getqflist(), s:every), [], 'EDA report: edits behind a filter')
call s:key('f', 1)
silent undo
silent undo
call s:key('F')
call TEqual(s:off(getqflist(), s:every), [], 'EDA report: after undo')
" A file that is written and left is unloaded without 'hidden'.
call s:key('e', 1)
call append(0, ['// f', '// g', '// h'])
silent write
silent bunload
call TFalse(bufloaded(s:a), 'unloaded')
call s:key('F')
call bufload(s:a)
call TEqual(s:off(getqflist(), s:every), [], 'EDA report: a file written and unloaded')
call TDone('test_qf_moved')
