" The lint findings of a whole chip: said once by file and kind, by the server and
" in the baseline, and shown while the rest of the list is still being made.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore lines=40 columns=150
let s:dir = TCopyFixture('lint_all')
call cavim#config_set({'lint_baseline_dir': s:dir . '/.baseline'})

" ---- the server's compact answer is the plain one ------------------------------
execute 'edit' fnameescape(s:dir . '/m_top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:c in ['lint', 'lintAll']
  let s:plain = cavim#lsp#execute('lazyverilog.' . s:c, [cavim#lsp#buffer_uri()])
  let s:compact = cavim#lsp#execute('lazyverilog.' . s:c, [cavim#lsp#buffer_uri(), 'compact'])
  call TEqual(sort(keys(s:compact.result)), ['files', 'kinds'], s:c . ': compact')
  let s:items = cavim#lint#decode(s:plain.result, v:null)
  call TTrue(!empty(s:items), s:c . ': findings')
  call TEqual(cavim#lint#expand(s:compact.result), s:items, s:c . ': the same findings')
  call TEqual(cavim#lint#compact(s:items), s:compact.result, s:c . ': an older server''s list in the same form')
endfor

" ---- compare: as finding by finding --------------------------------------------
" What cavim#lintdelta#compare() was before.  Of several with one text it took the
" last ones for new, wherever they were added (test_lint_moved): how many
" there are of each text is what it still tells.
function! s:reference(old, current) abort
  let l:Key = {d -> json_encode([d.filename, d.type, d.class, d.text])}
  let l:Pos = {d -> json_encode([d.filename, d.type, d.class, d.text, d.lnum, d.col])}
  let [l:out, l:positions, l:counts, l:rest] = [{'new': [], 'existing': [], 'resolved': []}, {}, {}, []]
  for l:d in a:old
    let l:positions[l:Pos(l:d)] = get(l:positions, l:Pos(l:d), 0) + 1
    let l:counts[l:Key(l:d)] = get(l:counts, l:Key(l:d), 0) + 1
  endfor
  for l:d in a:current
    if get(l:positions, l:Pos(l:d), 0)
      let l:positions[l:Pos(l:d)] -= 1
      let l:counts[l:Key(l:d)] -= 1
      call add(l:out.existing, l:d)
    else
      call add(l:rest, l:d)
    endif
  endfor
  for l:d in l:rest
    let l:known = get(l:counts, l:Key(l:d), 0)
    if l:known
      let l:counts[l:Key(l:d)] -= 1
    endif
    call add(l:known ? l:out.existing : l:out.new, l:d)
  endfor
  for l:d in a:old
    if l:counts[l:Key(l:d)] && l:positions[l:Pos(l:d)]
      let l:counts[l:Key(l:d)] -= 1
      let l:positions[l:Pos(l:d)] -= 1
      call add(l:out.resolved, l:d)
    endif
  endfor
  return l:out
endfunction
function! s:sorted(items) abort
  return sort(map(copy(a:items), 'json_encode([v:val.filename, v:val.lnum, v:val.col, v:val.type, v:val.class, v:val.text])'))
endfunction
function! s:texts(items) abort
  return sort(map(copy(a:items), 'json_encode([v:val.filename, v:val.type, v:val.class, v:val.text])'))
endfunction
let s:seed = srand(20261222)
function! s:some(files, most) abort
  let l:items = []
  for l:f in a:files
    for l:i in range(rand(s:seed) % a:most)
      call add(l:items, {'filename': l:f, 'lnum': rand(s:seed) % 4, 'col': rand(s:seed) % 2, 'type': 'EW'[rand(s:seed) % 2],
            \ 'class': ['', '[naming]'][rand(s:seed) % 2], 'text': ['a', 'b', "c\nd"][rand(s:seed) % 3]})
    endfor
  endfor
  return l:items
endfunction
let s:bad = 0
for s:i in range(150)
  let s:old = s:some(filter(['/a', '/b', '/c'], 'rand(s:seed) % 4'), 9)
  let s:now = s:i % 5 ? s:some(filter(['/a', '/b', '/d'], 'rand(s:seed) % 4'), 9) : deepcopy(s:old)
  let s:want = s:reference(s:old, s:now)
  let s:got = cavim#lintdelta#compare(s:old, s:now)
  let s:bad += map(copy(s:want), 's:texts(v:val)') !=# map(copy(s:got), 's:texts(v:val)')
  " Each finding is in one of them, as it is.
  let s:bad += s:sorted(s:got.new + s:got.existing) !=# s:sorted(s:now)
  let s:rest = s:sorted(s:old)
  for s:d in s:sorted(s:got.resolved)
    let s:at = index(s:rest, s:d)
    let s:bad += s:at < 0
    if s:at >= 0 | call remove(s:rest, s:at) | endif
  endfor
  let s:bad += s:now ==# s:old && !empty(s:got.new + s:got.resolved)
endfor
call TEqual(s:bad, 0, 'compare: random findings')

" ---- the baseline of many findings ---------------------------------------------
call writefile(['module m_top;'] + repeat(['wire a;  '], 1200) + ['endmodule'], s:dir . '/m_top.sv')
call writefile(['', '[lint.style]', 'trailing_whitespace = true'], s:dir . '/lazyverilog.toml', 'a')
edit!
CvRescan
LintBaseline
call cavim#qf#finish()
let s:n = getqflist({'size': 0}).size
call TTrue(s:n >= 1200, 'many findings: ' . s:n)
let s:file = glob(s:dir . '/.baseline/*.json', 0, 1)[0]
call TEqual(json_decode(readfile(s:file)[0]).version, 2, 'said once each')
LintNew
call TMatch(execute('messages'), 'new=0 existing=' . s:n . ' resolved=0', 'read again')
call setline(5, 'wire a;')
call setline(8, 'wire b;  ')
call append(1, '// moved')
messages clear
LintNew all
call TMatch(execute('messages'), 'new=0 existing=' . (s:n - 2) . ' resolved=2', 'a blank and a second declaration of a are gone, the others moved')
let s:data = json_decode(readfile(s:file)[0])
for [s:what, s:bad] in [['a kind that is not there', [[s:data.files[0][0], [99], [1], [[1, 1, 0]]]]],
      \ ['a row of another form', [[s:data.files[0][0], [0], [1], [[1, 'x', 0]]]]], ['a file of another form', [['x']]]]
  call writefile([json_encode(extend(copy(s:data), {'files': s:bad}))], s:file)
  messages clear
  LintNew
  call TMatch(execute('messages'), 'invalid baseline', s:what . ' is refused')
endfor

" ---- a long list ----------------------------------------------------------------
function! s:table(n, prefix) abort
  let l:rows = map(range(a:n / 2), '[v:val + 1, 3, v:val % 10 == 0]')
  let l:count = a:n / 20
  return {'files': map(['m_top.sv', 'm_sub.sv'], {_, f -> [s:dir . '/' . f, [0, 1], [a:n / 2 - l:count, l:count], copy(l:rows)]}),
        \ 'kinds': [['W', a:prefix . '[style] blank', 'style', []], ['E', a:prefix . 'odd', '', ["odd\\", 'lines']]]}
endfunction
function! s:wait(id, n) abort
  for l:i in range(1000)
    if getqflist({'id': a:id, 'size': 0}).size >= a:n | break | endif
    sleep 10m
  endfor
  return getqflist({'id': a:id, 'size': 0}).size
endfunction
let s:one = s:table(20000, '')
call cavim#lint#show('Cavim LintAll', s:one, 0)
let s:first = getqflist({'id': 0}).id
let s:size = getqflist({'size': 0}).size
call TTrue(s:size > 40 && s:size < 20000, 'the first rows are there at once: ' . s:size)
call cavim#lint#show('Cavim LintNew', s:table(8000, 'x '), 1)
let s:second = getqflist({'id': 0}).id
call TEqual([s:wait(s:first, 20000), s:wait(s:second, 8000)], [20000, 8000], 'the rest of both lists follows')
let s:items = getqflist({'id': s:first, 'items': 0}).items
call TEqual(map(s:items[9998:10001], '[fnamemodify(bufname(v:val.bufnr), ":t"), v:val.lnum, v:val.col, v:val.type, v:val.text]'),
      \ [['m_top.sv', 9999, 3, 'W', '[style] blank'], ['m_top.sv', 10000, 3, 'W', '[style] blank'],
      \ ['m_sub.sv', 1, 3, 'E', 'odd'], ['m_sub.sv', 2, 3, 'W', '[style] blank']], 'in order')
call TEqual(len(filter(copy(s:items), 'v:val.user_data.cv_source ==# "Lint" && v:val.valid')), 20000, 'all with their data')
call TEqual(s:items[0].user_data, {'cv_source': 'Lint', 'cv_category': 'other', 'cv_original': ["odd\\", 'lines'],
      \ 'cv_path': s:dir . '/m_top.sv'}, 'original message')
call TTrue(empty(filter(copy(s:items), {i, d -> d.lnum != i % 10000 + 1})), 'none twice, none left out')

" Filters work on all of it at any time, and stay on the finding.
silent colder
copen
call cursor(12012, 1)
let g:cavim.test_selects = [2]
normal f
call TEqual(g:cavim_last_select, ['All', 'other (2000)', 'style (18000)'], 'counts of all rows')
call TEqual([line('.'), getqflist({'idx': 0}).idx, matchstr(getline('.'), '[^/]*$')], [10810, 10810, 'm_sub.sv|2012 col 3 warning| [style] blank'], 'same finding')
call TMatch(getqflist({'title': 0}).title, '\[style 18000/20000\]', 'title')
let g:cavim.test_selects = [1]
normal e
call TEqual(getqflist({'size': 0, 'title': 0}), {'size': 0, 'title': 'Cavim LintAll [Error style 0/20000]'}, 'both filters')
normal F
call TTrue(getqflist({'size': 0}).size < 20000, 'the rest is on its way')
let g:cavim.test_selects = [1]
normal f
call TEqual([getqflist({'size': 0}).size, line('$')], [2000, 2000], 'a filter before it is there')
sleep 100m
call TEqual(getqflist({'size': 0}).size, 2000, 'and nothing of the whole list comes after it')
normal F
call TEqual(s:wait(s:first, 20000), 20000, 'whole again')
call TEqual(line('$'), 20000, 'in the window')

" Another list in its place gets none of the rows.
call cavim#lint#show('Cavim LintAll', s:one, 0)
call setqflist([], 'r', {'title': 'other', 'items': [{'text': 'x'}], 'context': {}})
sleep 100m
call TEqual(getqflist({'size': 0}).size, 1, 'replaced')
call cavim#lint#show('Cavim LintAll', s:one, 0)
call cavim#qf#finish()
call TEqual(getqflist({'size': 0}).size, 20000, 'for a script: all of it now')
call TDone('test_lint_huge')
