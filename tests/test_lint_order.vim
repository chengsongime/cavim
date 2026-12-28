" The order of the lint lists: errors, what can be a fault, style.  Of a file that
" a syntax error spoils the first one is the head of the list, and the errors that
" can follow from it are its end, whole and with a category of their own.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore columns=250
let s:dir = TCopyFixture('lint_order')
call cavim#config_set({'lint_baseline_dir': s:dir . '/.baseline'})

" The list as [FILE, line, type, category].
function! s:rows() abort
  call cavim#qf#finish()
  return map(getqflist(), '[fnamemodify(bufname(v:val.bufnr), ":t:r"), v:val.lnum, v:val.type, v:val.user_data.cv_category]')
endfunction
function! s:said(command) abort
  messages clear
  execute a:command
  return execute('messages')
endfunction

" ---- the server says which errors are of syntax ---------------------------------
execute 'edit' fnameescape(s:dir . '/a_style.v')
call TTrue(TWaitForServer(), 'server ready')
let s:all = cavim#lsp#execute('lazyverilog.lintAll', [cavim#lsp#buffer_uri(), 'compact']).result
let s:syntax = map(copy(get(s:all, 'syntax', [])), 's:all.kinds[v:val][2]')
call TTrue(index(s:syntax, 'expected statement') >= 0, 'a missing end is one: ' . string(s:syntax))
call TTrue(empty(filter(copy(s:syntax), 'v:val =~# "undeclared"')), 'an undeclared name is none')
let s:errors = 0
for s:file in filter(copy(s:all.files), 'v:val[0] =~# "m_broken"')
  let s:errors = len(filter(copy(s:file[3]), 's:all.kinds[s:file[1][v:val[2]]][0] ==# "E"'))
endfor
call TTrue(s:errors > 20, 'a flood: ' . s:errors)

" ---- LintAll ---------------------------------------------------------------------
let s:text = s:said('LintAll')
let s:rows = s:rows()
call TEqual(len(s:rows), cavim#qf#size(s:all), 'nothing is left out')
call TEqual(s:rows[:3], [['m_broken', 7, 'E', 'other'], ['z_undeclared', 4, 'E', 'other'],
      \ ['a_style', 6, 'W', 'other'], ['a_style', 7, 'W', 'other']], 'the syntax error, the other error, then widths')
call TEqual(filter(copy(s:rows), 'v:val[2] !=# "E" && v:val[3] !=# "other"'),
      \ [['a_style', 1, 'W', 'style'], ['a_style', 2, 'W', 'style'], ['a_style', 6, 'W', 'statement'], ['m_broken', 1, 'W', 'style'],
      \ ['m_broken', 5, 'W', 'statement'], ['z_undeclared', 4, 'W', 'style']], 'then style, by file and line')
let s:tail = s:rows[-(s:errors - 1):]
call TEqual(uniq(map(copy(s:tail), '[v:val[0], v:val[2], v:val[3]]')), [['m_broken', 'E', 'follow-on']], 'what can follow is the end')
call TFalse(s:rows[-s:errors][3] ==# 'follow-on', 'and only that')
call TEqual(map(copy(s:tail), 'v:val[1]'), sort(map(copy(s:tail), 'v:val[1]'), 'n'), 'by line')
call TEqual(getqflist()[0].text, printf('expected statement (+%d errors in this file that can follow from it: end of the list)', s:errors - 1), 'the head says so')
call TMatch(s:text, printf('LintAll: %d violation(s), %d of them can follow from a syntax error (end of the list)', len(s:rows), s:errors - 1), 'and the message')
cc 1
call TEqual([expand('%:t'), line('.')], ['m_broken.v', 7], 'the first jump goes to the fault')

" The keys work on the parts.
copen
let g:cavim.test_selects = [1]
normal f
call TEqual(g:cavim_last_select[1], printf('follow-on (%d)', s:errors - 1), 'f offers them')
call TEqual(getqflist({'size': 0}).size, s:errors - 1, 'alone')
normal F
call TEqual(s:rows(), s:rows, 'and the whole list again')
cclose

" ---- Lint of the broken file, LintReport, LintBaseline, LintNew ------------------------
execute 'edit' fnameescape(s:dir . '/m_broken.v')
call TMatch(s:said('Lint'), printf(', %d of them can follow', s:errors - 1), 'Lint')
call TEqual([s:rows()[0], s:rows()[-1][3]], [['m_broken', 7, 'E', 'other'], 'follow-on'], 'the same order')
let s:text = s:said('LintBaseline')
call TMatch(s:text, printf('follow-on=%d', s:errors - 1), 'LintBaseline counts them')
call TEqual(s:rows()[0][:2], ['m_broken', 7, 'E'], 'LintBaseline: the same head')
call TMatch(getqflist()[0].text, '^\[baseline/functional\] expected statement (+\d\+ errors', 'with its status')
call TMatch(s:said('LintNew all'), 'new=0 existing=' . len(s:rows) . ' resolved=0', 'the baseline has what the check found')
call setline(6, '        if (i_a[0]) o_y = 8''d0; end')
call s:said('Lint')
call TFalse(index(map(s:rows(), 'v:val[3]'), 'follow-on') >= 0, 'after the correction there are none')
call TMatch(s:said('LintNew all'), 'resolved=[1-9]', 'LintNew: they are gone')
call TEqual(filter(map(getqflist(), 'v:val.text'), 'v:val =~# "can follow"'), [], 'and what is resolved has no head')

" ---- few errors stay where they are ----------------------------------------------------
let s:kinds = [['E', 'expected', '', []], ['E', 'undeclared', '', []], ['W', 'blank', 'style', []]]
function! s:arrange(errors, ranks) abort
  let l:kinds = deepcopy(s:kinds)
  let l:rows = [[1, 1, 1]] + map(range(2, a:errors), '[v:val, 1, 0]') + [[99, 1, 2]]
  let l:files = cavim#lint#arrange([['/a.v', [0, 1, 2], [a:errors - 1, 1, 1], l:rows]], l:kinds, a:ranks).files
  let l:n = 0
  for l:f in l:files
    let l:rows = len(l:f) > 4 ? filter(copy(l:f[3]), 'l:f[4][v:val[2]]') : l:f[3]
    let l:n += len(l:rows)
    for l:k in range(len(l:f[1]))
      call TEqual(len(filter(copy(l:rows), 'v:val[2] == l:k')), (len(l:f) > 4 && !l:f[4][l:k] ? 0 : l:f[2][l:k]), 'the counts are those of the rows')
    endfor
  endfor
  call TEqual(l:n, a:errors + 1, 'every row once')
  let l:table = {'files': l:files, 'kinds': l:kinds}
  call cavim#lint#show('Cavim Lint', l:table, 1)
  let l:out = map(getqflist(), '[v:val.lnum, v:val.user_data.cv_category]')
  return [len(l:out), l:out[0], l:out[1], l:out[-1]]
endfunction
call TEqual(s:arrange(20, [0, 1, 4]), [21, [1, 'other'], [2, 'other'], [99, 'style']], '20 errors: by line')
call TEqual(s:arrange(21, [0, 1, 4]), [22, [2, 'other'], [99, 'style'], [21, 'follow-on']], '21: the syntax error first')
call TEqual(s:arrange(40, [1, 1, 4]), [41, [1, 'other'], [2, 'other'], [99, 'style']], 'no syntax error (or an older server): by line')
call TEqual(cavim#lint#ranks([['W', '[naming]', 'x'], ['E', '[naming]', 'x'], ['W', '[statement]', 'case statement missing default item'],
      \ ['W', '[statement]', 'raw always block should use always_comb, always_ff, or always_latch'], ['W', '', 'truncates'],
      \ ['W', '[lazyverilog]', 'x'], ['E', '', 'x'], ['I', '[style]', 'x']], []), [4, 2, 3, 4, 3, 3, 1, 4], 'ranks')
call TEqual(cavim#lint#ranks([['E', '', 'x'], ['E', '', 'y']], [1]), [1, 0], 'an error of syntax')
call TDone('test_lint_order')
