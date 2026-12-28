" D6. Keep ownership and reversible filters on the quickfix list, not on
" its window. Vim reuses the same buffer for unrelated lists and :colder.
let s:popup = 0
let s:keys = {'p': 'preview()', 's': 'source()', 'f': "filter('category')",
      \ 'e': "filter('severity')", 'F': "filter('')", '<CR>': 'jump()',
      \ '<2-LeftMouse>': 'jump()'}

function! cavim#qf#report(source, title, items, ...) abort
  let l:files = a:0 ? a:1 : {}
  for l:i in a:items
    let l:ud = get(l:i, 'user_data', {})
    let l:ud.cv_source = a:source
    let l:ud.cv_category = get(l:ud, 'cv_category', matchstr(l:i.text, '^\[\zs[^]]\+'))
    if empty(l:ud.cv_category)
      let l:ud.cv_category = 'other'
    endif
    let l:path = get(l:i, 'filename', '')
    if !empty(l:path)
      let l:ud.cv_path = fnamemodify(l:path, ':p')
      let l:file = get(l:files, l:ud.cv_path, {})
      if type(l:file) == v:t_dict && type(get(l:file, 'sha256', 0)) == v:t_string
        let l:ud.cv_sha = l:file.sha256
      endif
    endif
    let l:i.user_data = l:ud
  endfor
  return {'title': a:title, 'items': a:items, 'quickfixtextfunc': 'cavim#qf#lines',
        \ 'context': {'cv_source': a:source, 'base': a:title, 'display': a:title, 'filters': {}}}
endfunction

" The lines of a tool's report, as Vim writes them but for long paths: those
" would push the message out of the window.  Of them the end is shown.
let s:path_width = 40
function! cavim#qf#lines(info) abort
  let l:names = {0: ''}
  let l:types = {'E': ' error', 'W': ' warning', 'I': ' info', 'N': ' note'}
  let l:lines = []
  for l:i in getqflist({'id': a:info.id, 'items': 0}).items[a:info.start_idx - 1 : a:info.end_idx - 1]
    if !has_key(l:names, l:i.bufnr)
      let l:names[l:i.bufnr] = s:short_path(fnamemodify(bufname(l:i.bufnr), ':p:~:.'))
    endif
    call add(l:lines, l:names[l:i.bufnr] . '|' . (l:i.lnum ? l:i.lnum . (l:i.col ? ' col ' . l:i.col : '')
          \ . get(l:types, l:i.type, '') : '') . '| ' . substitute(trim(l:i.text), '\n', ' ', 'g'))
  endfor
  return l:lines
endfunction

function! s:short_path(path) abort
  if a:path =~# '/runs/[^/]\+/[^/]\+$'  " a run's own log
    return fnamemodify(a:path, ':t')
  endif
  if strwidth(a:path) <= s:path_width
    return a:path
  endif
  let l:parts = split(a:path, '/')
  let l:end = remove(l:parts, -1)
  while !empty(l:parts) && strwidth(l:parts[-1] . l:end) + 3 <= s:path_width
    let l:end = remove(l:parts, -1) . '/' . l:end
  endwhile
  return '…/' . l:end
endfunction

" ---- a report as a table ------------------------------------------------------
" A chip has 200,000 lint findings of some thousand kinds, and Vim takes 10 us to
" make a list entry.  So the report is a table that says files and kinds once:
"   files  [path, [kind...], [count...], [[lnum, col, i]...]], i a place in the
"          file's list of kinds, which count counts
"          A fifth item, a 0 or 1 for each of those kinds: only the rows of kinds
"          with a 1 are meant, and s:rows() takes the others out when somebody looks.
"   kinds  [type, text, category, lines of the original message or []]
"   whole  maybe: files with the same rows in fewer parts, which is faster to count
" The list shows its first rows at once.  The others follow while Vim is idle.
" Filters work on the table (context.table, and context.all while one is set).
" Vim moves the entries of a list with the lines of their files, but not the rows
" of a table: texts, by buffer, has what the rows are about, and s:entries()
" finds their lines in the text of now.
let s:first = 3000    " rows at once
let s:soon = 0.03     " seconds for them when more follow
let s:slice = 0.006   " seconds of rows at a time after that
let s:fills = {}      " by list ID: what is left to add
let s:timer = 0
let s:texts = {}      " by buffer: the last text kept, for tables to share

augroup cavim_qf_texts
  autocmd!
augroup END

function! s:text(b) abort
  let l:tick = getbufvar(a:b, 'changedtick')
  if get(get(s:texts, a:b, {}), 'tick') isnot l:tick
    let s:texts[a:b] = {'tick': l:tick, 'lines': getbufline(a:b, 1, '$')}
  endif
  return s:texts[a:b]
endfunction

" A file that is read after its report was made: its text for all tables that
" have none.
function! s:read(b) abort
  let l:kept = 0
  for l:n in range(1, getqflist({'nr': '$'}).nr)
    let l:c = getqflist({'nr': l:n, 'context': 0}).context
    let l:of = type(l:c) == v:t_dict ? get(l:c, 'table', l:c) : {}
    if has_key(l:of, 'texts')
      let l:kept = 1
      if empty(getbufvar(a:b, '&buftype')) && !has_key(l:of.texts, a:b)
        let l:of.texts[a:b] = s:text(a:b)
      endif
    endif
  endfor
  if !l:kept
    autocmd! cavim_qf_texts
    let s:texts = {}
  endif
endfunction

" a:rows of buffer a:b with the lines they have now.
function! s:moved(table, b, rows) abort
  let l:old = get(get(a:table, 'texts', {}), a:b, {})
  let l:loaded = bufloaded(a:b)
  if empty(l:old) || (l:loaded && getbufvar(a:b, 'changedtick') == l:old.tick)
    return a:rows
  endif
  " A file that was written and left, without 'hidden', is on the disk only.
  let l:path = fnamemodify(bufname(a:b), ':p')
  let l:now = l:loaded ? getbufvar(a:b, 'changedtick') : printf('%d %d', getftime(l:path), getfsize(l:path))
  if get(l:old, 'now', 0) isnot l:now
    let l:lines = l:loaded ? getbufline(a:b, 1, '$') : filereadable(l:path) ? cavim#lsp#file_lines(l:path) : l:old.lines
    let l:old.hunks = diff(l:old.lines, l:lines, {'output': 'indices'})
    let [l:old.now, l:old.last] = [l:now, len(l:lines)]
  endif
  if empty(l:old.hunks) | return a:rows | endif
  let [l:out, l:h, l:by, l:before] = [[], 0, 0, 0]
  for l:row in a:rows
    let l:line = l:row[0]
    if l:line < l:before
      let [l:h, l:by] = [0, 0]
    endif
    let l:before = l:line
    while l:h < len(l:old.hunks) && l:line > l:old.hunks[l:h].from_idx + l:old.hunks[l:h].from_count
      let l:hunk = l:old.hunks[l:h]
      let l:by = l:hunk.to_idx + l:hunk.to_count - l:hunk.from_idx - l:hunk.from_count
      let l:h += 1
    endwhile
    let l:to = l:line + l:by
    if l:h < len(l:old.hunks) && l:line > l:old.hunks[l:h].from_idx
      " One of the lines that changed.
      let l:hunk = l:old.hunks[l:h]
      let l:to = l:hunk.to_idx + 1 + min([l:line - l:hunk.from_idx - 1, max([0, l:hunk.to_count - 1])])
    endif
    call add(l:out, l:to == l:line ? l:row : [max([1, min([l:to, l:old.last])])] + l:row[1:])
  endfor
  return l:out
endfunction

" The entries of a report that is no table, a:items as they were when a:texts was
" kept, with the lines they have now.
function! s:moved_items(texts, items) abort
  let l:by = {}
  for l:i in range(len(a:items))
    let l:item = a:items[l:i]
    if l:item.bufnr && l:item.lnum
      let l:by[l:item.bufnr] = add(get(l:by, l:item.bufnr, []), [l:item.lnum, l:i])
    endif
  endfor
  let l:out = copy(a:items)
  for [l:b, l:rows] in items(l:by)
    for [l:line, l:i] in s:moved({'texts': a:texts}, str2nr(l:b), l:rows)
      if l:line != l:out[l:i].lnum
        let l:out[l:i] = extend(copy(l:out[l:i]), {'lnum': l:line})
      endif
    endfor
  endfor
  return l:out
endfunction

" a:file with only the kinds that a:keep has a 1 for, or [].
function! cavim#qf#part(file, keep) abort
  let l:keep = len(a:file) > 4 ? map(copy(a:keep), 'v:val && a:file[4][v:key]') : a:keep
  if index(l:keep, 1) < 0 | return [] | endif
  return index(a:keep, 0) < 0 ? a:file : a:file[:3] + [l:keep]
endfunction

function! s:rows(file) abort
  if len(a:file) > 4
    let l:keep = remove(a:file, 4)
    let a:file[2] = map(copy(a:file[2]), 'l:keep[v:key] ? v:val : 0')
    let a:file[3] = filter(copy(a:file[3]), 'l:keep[v:val[2]]')
  endif
  return a:file[3]
endfunction

function! s:count(file) abort
  return len(a:file) > 4 ? eval(join(filter(copy(a:file[2]), 'a:file[4][v:key]'), '+')) : len(a:file[3])
endfunction

" The next n entries for what s:fill() returned.
function! s:entries(fill, n) abort
  let [l:items, l:n, l:files] = [[], a:n, a:fill.table.files]
  while l:n > 0 && a:fill.file < len(l:files)
    let l:rows = s:rows(l:files[a:fill.file])
    let [l:path, l:here; l:_] = l:files[a:fill.file]
    if a:fill.row == 0
      let l:kinds = map(copy(l:here), 'a:fill.table.kinds[v:val]')
      let l:full = empty(l:path) ? '' : fnamemodify(l:path, ':p')
      let a:fill.bufnr = empty(l:path) ? 0 : bufadd(l:path)
      let a:fill.types = map(copy(l:kinds), 'v:val[0]')
      let a:fill.texts = map(copy(l:kinds), 'v:val[1]')
      let a:fill.data = map(l:kinds, {_, k -> extend(extend({'cv_source': a:fill.source,
            \ 'cv_category': empty(k[2]) ? 'other' : k[2]}, empty(l:full) ? {} : {'cv_path': l:full}),
            \ empty(k[3]) ? {} : {'cv_original': k[3]})})
    endif
    let [l:bufnr, l:types, l:texts, l:data] = [a:fill.bufnr, a:fill.types, a:fill.texts, a:fill.data]
    let l:part = l:rows[a:fill.row : a:fill.row + l:n - 1]
    let l:n -= len(l:part)
    let a:fill.row += len(l:part)
    if a:fill.row >= len(l:rows)
      let a:fill.file += 1
      let a:fill.row = 0
    endif
    call extend(l:items, map(s:moved(a:fill.table, l:bufnr, l:part), '{"bufnr": l:bufnr, "lnum": v:val[0], "col": v:val[1], "type": l:types[v:val[2]],
          \ "text": l:texts[v:val[2]], "user_data": l:data[v:val[2]]}'))
  endwhile
  return l:items
endfunction

" a:rows at once, or as many as a moment allows when it is not all: at least a:least.
function! s:put(action, what, source, table, rows, least) abort
  let l:fill = {'table': a:table, 'source': a:source, 'file': 0, 'row': 0}
  let l:t = reltime()
  let l:long = cavim#qf#size(a:table) > a:rows
  let l:items = []
  while len(l:items) < a:rows && l:fill.file < len(a:table.files)
        \ && (!l:long || len(l:items) < a:least || reltimefloat(reltime(l:t)) < s:soon)
    call extend(l:items, s:entries(l:fill, l:long ? min([100, a:rows - len(l:items)]) : a:rows))
  endwhile
  call setqflist([], a:action, extend({'items': l:items}, a:what))
  let l:id = getqflist(has_key(a:what, 'nr') ? {'nr': a:what.nr, 'id': 0} : {'id': get(a:what, 'id', 0)}).id
  if has_key(s:fills, l:id)  " of what the list had before
    call remove(s:fills, l:id)
  endif
  if l:fill.file < len(a:table.files)
    let s:fills[l:id] = l:fill
    call s:go_on()
  endif
endfunction

function! s:go_on() abort
  if !s:timer && !empty(s:fills)
    let s:timer = timer_start(1, function('s:more'))
  endif
endfunction

function! s:more(timer) abort
  let s:timer = 0
  let l:t = reltime()
  for [l:id, l:fill] in items(s:fills)
    let l:id = str2nr(l:id)
    while l:fill.file < len(l:fill.table.files)
      let l:context = getqflist({'id': l:id, 'context': 0}).context
      if type(l:context) != v:t_dict || get(l:context, 'table', {}) isnot l:fill.table
        break  " gone, or another report now
      endif
      if reltimefloat(reltime(l:t)) > s:slice
        return s:go_on()
      endif
      call setqflist([], 'a', {'id': l:id, 'items': s:entries(l:fill, 200)})
    endwhile
    call remove(s:fills, l:id)
  endfor
endfunction

" All rows that are still to come, now: for a script that reads the list.
function! cavim#qf#finish() abort
  let l:slice = s:slice
  try
    let s:slice = 1.0e9
    call s:more(0)
  finally
    let s:slice = l:slice
  endtry
endfunction

" A list of a:source titled a:title with a:table's rows.  a:action as for
" setqflist(), 'r' replaces the list with number a:nr.
function! cavim#qf#set_table(action, source, title, table, nr) abort
  let l:table = extend({'texts': {}}, a:table)
  let l:paths = {}
  call map(copy(l:table.files), 'empty(v:val[0]) ? 0 : extend(l:paths, {fnamemodify(v:val[0], ":p"): 1})')
  for l:b in getbufinfo({'bufloaded': 1})
    if has_key(l:paths, l:b.name)
      let l:table.texts[l:b.bufnr] = s:text(l:b.bufnr)
    endif
  endfor
  autocmd! cavim_qf_texts BufReadPost * call s:read(str2nr(expand('<abuf>')))
  call s:put(a:action, extend({'title': a:title, 'context': {'cv_source': a:source, 'base': a:title,
        \ 'display': a:title, 'filters': {}, 'table': l:table}}, a:nr ? {'nr': a:nr} : {}),
        \ a:source, l:table, s:first, 100)
endfunction

function! s:values(table, key) abort
  return map(copy(a:table.kinds), a:key ==# 'category' ? 'empty(v:val[2]) ? "other" : v:val[2]'
        \ : 's:severity({"type": v:val[0]})')
endfunction

" How many rows of a:table have each category, or severity (a:key).
function! cavim#qf#counts(table, key) abort
  let l:values = s:values(a:table, a:key)
  let l:names = uniq(sort(copy(l:values)))
  let l:places = {}
  call map(copy(l:names), 'extend(l:places, {v:val: v:key})')
  let l:place = map(l:values, 'l:places[v:val]')
  let l:sums = repeat([0], len(l:names))
  for l:file in get(a:table, 'whole', a:table.files)
    let l:i = 0
    let l:counts = len(l:file) > 4 ? map(copy(l:file[2]), 'l:file[4][v:key] ? v:val : 0') : l:file[2]
    for l:kind in l:file[1]
      let l:sums[l:place[l:kind]] += l:counts[l:i]
      let l:i += 1
    endfor
  endfor
  let l:out = {}
  call map(l:names, 'l:sums[v:key] ? extend(l:out, {v:val: l:sums[v:key]}) : 0')
  return l:out
endfunction

" The rows of a:table that have a:filters' values.
function! cavim#qf#matching(table, filters) abort
  let l:keep = repeat([1], len(a:table.kinds))
  for [l:key, l:value] in items(a:filters)
    let l:values = s:values(a:table, l:key)
    call map(l:keep, 'v:val && l:values[v:key] ==# l:value')
  endfor
  let l:files = []
  for l:file in a:table.files
    let l:part = cavim#qf#part(l:file, map(copy(l:file[1]), 'l:keep[v:val]'))
    if !empty(l:part)
      call add(l:files, l:part)
    endif
  endfor
  return extend({'files': l:files, 'kinds': a:table.kinds}, has_key(a:table, 'texts') ? {'texts': a:table.texts} : {})
endfunction

" How many rows a:table has.
function! cavim#qf#size(table) abort
  let l:n = 0
  for l:file in get(a:table, 'whole', a:table.files)
    let l:n += s:count(l:file)
  endfor
  return l:n
endfunction

" The place in a:to, from 1, of the row that is line a:line of a:from; else 1.
" Tables made from one another have the same row Lists.
function! s:same_row(from, line, to) abort
  let l:line = a:line - 1
  for l:file in a:from.files
    if l:line >= s:count(l:file)
      let l:line -= s:count(l:file)
      continue
    endif
    let l:n = 0
    for l:other in a:to.files
      if l:other[0] ==# l:file[0] && l:other[1] is l:file[1]
        let l:row = s:rows(l:file)[l:line]
        let l:i = indexof(s:rows(l:other), {_, r -> r is l:row})
        return l:i < 0 ? 1 : l:n + l:i + 1
      endif
      let l:n += s:count(l:other)
    endfor
  endfor
  return 1
endfunction

function! s:report(nr) abort
  let l:q = getqflist({'nr': a:nr, 'id': 0, 'title': 0, 'context': 0, 'changedtick': 0})
  let l:c = get(l:q, 'context', '')
  if type(l:c) != v:t_dict || !has_key(l:c, 'cv_source') || get(l:c, 'display', '') !=# l:q.title
    return {}
  endif
  " External :setqflist(..., 'r') may reuse both title and context.
  let l:first = get(getqflist({'id': l:q.id, 'idx': 1, 'items': 0}).items, 0, {})
  let l:ud = get(l:first, 'user_data', '')
  return empty(l:first) || (type(l:ud) == v:t_dict && get(l:ud, 'cv_source', '') ==# l:c.cv_source) ? l:q : {}
endfunction

function! cavim#qf#close() abort
  if s:popup
    call popup_close(s:popup)
    let s:popup = 0
  endif
endfunction

function! cavim#qf#visible() abort
  return s:popup && !empty(popup_getpos(s:popup))
endfunction

" q in a quickfix or location list: closed, back in the window before.
function! cavim#qf#quit() abort
  let l:from = win_getid(winnr('#'))
  try
    close
  catch /^Vim\%((\a\+)\)\=:E444:/
    return cavim#ui#warn('This is the only window')
  endtry
  call win_gotoid(l:from)
endfunction

function! cavim#qf#attach() abort
  " Updating a hidden location list can fire FileType in a temporary
  " window whose loclist flag is false. Check the actual list buffer.
  if &buftype ==# 'quickfix' && empty(maparg('q', 'n'))
    nnoremap <silent> <buffer> q :<C-U>call cavim#qf#quit()<CR>
  endif
  " Vim's own line cuts a long title at its beginning, where it says what the list is.
  if &buftype ==# 'quickfix' && &l:statusline =~# 'quickfix_title' && &l:statusline !~# '%<'
    let &l:statusline = substitute(&l:statusline, '%=', '%<%=', '')
  endif
  if &buftype !=# 'quickfix' || bufnr('%') != getqflist({'qfbufnr': 0}).qfbufnr
    return
  endif
  call cavim#qf#close()
  call cavim#eda#close_detail()
  " During FileType Vim may still expose the old context on replacement.
  let l:first = get(getqflist({'idx': 1, 'items': 0}).items, 0, {})
  let l:ud = get(l:first, 'user_data', '')
  let l:ours = empty(l:first) ? !empty(s:report(0))
        \ : type(l:ud) == v:t_dict && has_key(l:ud, 'cv_source')
  for [l:key, l:action] in items(s:keys)
    let l:map = maparg(l:key, 'n', 0, 1)
    let l:rhs = ':<C-U>call cavim#qf#' . l:action . '<CR>'
    if l:ours && !get(l:map, 'buffer', 0)
      execute 'nnoremap <silent> <buffer> ' . l:key . ' ' . l:rhs
    elseif !l:ours && get(l:map, 'buffer', 0) && l:map.rhs ==# l:rhs
      execute 'nunmap <buffer> ' . l:key
    endif
  endfor
endfunction

" Read exactly one item, even on a multi-thousand-entry LintAll list.
function! s:entry() abort
  let l:i = get(getqflist({'idx': line('.'), 'items': 0}).items, 0, {})
  return type(get(l:i, 'user_data', '')) == v:t_dict && has_key(l:i.user_data, 'cv_source') ? l:i : {}
endfunction

function! s:severity(item) abort
  return get({'E': 'Error', 'W': 'Warning', 'I': 'Info'}, a:item.type, 'Other')
endfunction

function! s:field(item, key) abort
  return a:key ==# 'category' ? a:item.user_data.cv_category : s:severity(a:item)
endfunction

" cavim#ui#select() with the lists as they are: rows that are still to come
" would change them.
function! s:select(items, prompt) abort
  let l:timer = s:timer
  if l:timer | call timer_pause(l:timer, 1) | endif
  try
    return cavim#ui#select(a:items, a:prompt)
  finally
    if l:timer | call timer_pause(l:timer, 0) | endif
  endtry
endfunction

" What cavim#qf#filter() does, for a report that is a table.
function! s:filter_table(q, key) abort
  let l:c = copy(a:q.context)
  let l:all = get(l:c, 'all', l:c.table)
  let l:f = copy(l:c.filters)
  if empty(a:key)
    if empty(l:f) | return | endif
    let l:f = {}
  else
    let l:counts = cavim#qf#counts(l:all, a:key)
    let l:values = sort(keys(l:counts))
    let l:i = s:select(['All'] + map(copy(l:values), 'printf("%s (%d)", v:val, l:counts[v:val])'), 'Filter by ' . a:key)
    if l:i < 0 | return | endif
    if l:i
      let l:f[a:key] = l:values[l:i - 1]
    elseif has_key(l:f, a:key)
      call remove(l:f, a:key)
    endif
  endif
  let l:now = getqflist({'id':0, 'changedtick':0})
  if l:now.id != a:q.id || l:now.changedtick != a:q.changedtick
    call cavim#ui#warn('Quickfix report changed. Filter again.')
    return
  endif
  let l:table = empty(l:f) ? l:all : cavim#qf#matching(l:all, l:f)
  let l:idx = s:same_row(l:c.table, line('.'), l:table)
  let l:c.filters = l:f
  let l:c.table = l:table
  let l:c.all = l:all
  let l:c.display = l:c.base
  if empty(l:f)
    call remove(l:c, 'all')
  else
    let l:c.display .= printf(' [%s %d/%d]', join(sort(values(l:f)), ' '), cavim#qf#size(l:table), cavim#qf#size(l:all))
  endif
  call s:put('r', extend({'id': a:q.id, 'context': l:c, 'title': l:c.display},
        \ empty(l:table.files) ? {} : {'idx': l:idx}), l:c.cv_source, l:table, max([s:first, l:idx + &lines]), l:idx + &lines)
  call cavim#qf#attach()
  call cursor(l:idx, 1)
  call cavim#ui#echo(l:c.display, 'None')
endfunction

" Select a source, then a specific run of that source if needed. No union
" of earlier runs with the current one, and no changes to the history stack.
function! cavim#qf#source() abort
  let l:by = {}
  for l:n in reverse(range(1, getqflist({'nr': '$'}).nr))
    let l:q = s:report(l:n)
    if !empty(l:q)
      let l:src = l:q.context.cv_source
      if !has_key(l:by, l:src)
        let l:by[l:src] = []
      endif
      call add(l:by[l:src], l:q)
    endif
  endfor
  let l:names = sort(keys(l:by))
  if empty(l:names)
    call cavim#ui#warn('No Cavim quickfix reports in history')
    return
  endif
  let l:i = s:select(l:names, 'Report source')
  if l:i < 0 | return | endif
  let l:reports = l:by[l:names[l:i]]
  let l:j = len(l:reports) == 1 ? 0 : s:select(
        \ map(copy(l:reports), 'v:val.nr . "  " . v:val.title'), 'Report (newest first)')
  if l:j < 0 | return | endif
  let l:target = l:reports[l:j]
  let l:now = getqflist({'id': l:target.id, 'nr': 0, 'changedtick': 0})
  if get(l:now, 'changedtick', -1) != l:target.changedtick || !get(l:now, 'nr', 0)
    call cavim#ui#warn('Quickfix report changed. Select again.')
    return
  endif
  silent execute l:now.nr . 'chistory'
  call cavim#qf#open()
endfunction

function! cavim#qf#filter(key) abort
  let l:q = s:report(0)
  if empty(l:q) | return | endif
  if has_key(l:q.context, 'table') | return s:filter_table(l:q, a:key) | endif
  let l:c = copy(l:q.context)
  let l:f = copy(l:c.filters)
  if !has_key(l:c, 'all')
    if empty(a:key) | return | endif
    " Vim moves the entries of a list with the lines of their files, not these.
    let l:c.all = getqflist()
    let l:c.texts = {}
    for l:item in l:c.all
      if l:item.bufnr && !has_key(l:c.texts, l:item.bufnr) && bufloaded(l:item.bufnr)
        let l:c.texts[l:item.bufnr] = s:text(l:item.bufnr)
      endif
    endfor
    autocmd! cavim_qf_texts BufReadPost * call s:read(str2nr(expand('<abuf>')))
  endif
  let l:row = has_key(l:c, 'order') ? get(l:c.order, line('.') - 1, -1) : line('.') - 1
  if empty(a:key)
    let l:f = {}
  else
    let l:counts = {}
    for l:item in l:c.all
      let l:value = s:field(l:item, a:key)
      let l:counts[l:value] = get(l:counts, l:value, 0) + 1
    endfor
    let l:values = sort(keys(l:counts))
    let l:labels = ['All'] + map(copy(l:values), 'printf("%s (%d)", v:val, l:counts[v:val])')
    let l:i = cavim#ui#select(l:labels, 'Filter by ' . a:key)
    if l:i < 0 | return | endif
    if l:i
      let l:f[a:key] = l:values[l:i - 1]
    elseif has_key(l:f, a:key)
      call remove(l:f, a:key)
    endif
  endif
  let l:now = getqflist({'id':0, 'changedtick':0})
  if l:now.id != l:q.id || l:now.changedtick != l:q.changedtick
    call cavim#ui#warn('Quickfix report changed. Filter again.')
    return
  endif
  let l:items = []
  let l:all = s:moved_items(l:c.texts, l:c.all)
  let l:c.order = []
  let l:c.filters = l:f
  let l:c.display = l:c.base
  for l:i in range(len(l:c.all))
    let l:item = l:all[l:i]
    if has_key(l:f, 'category') && s:field(l:item, 'category') !=# l:f.category
          \ || has_key(l:f, 'severity') && s:severity(l:item) !=# l:f.severity
      continue
    endif
    call add(l:items, l:item)
    call add(l:c.order, l:i)
  endfor
  let l:idx = max([1, index(l:c.order, l:row) + 1])
  if empty(l:f)
    call remove(l:c, 'all')
    call remove(l:c, 'texts')
    call remove(l:c, 'order')
  else
    let l:c.display .= printf(' [%s %d/%d]', join(sort(values(l:f)), ' '), len(l:items), len(l:c.all))
  endif
  let l:what = {'id': l:q.id, 'context': l:c, 'title': l:c.display, 'items': l:items}
  if !empty(l:items)
    let l:what.idx = l:idx
  endif
  call setqflist([], 'r', l:what)
  call cavim#qf#attach()
  call cursor(l:idx, 1)
  call cavim#ui#echo(l:c.display, 'None')
endfunction

" text of buffer b as the bytes a write puts into its file: the run's hash is
" of those.  UTF-16 text has no such string (it has NULs): the file itself,
" when the buffer has no changes.
function! s:encoded(b, path, text) abort
  let l:enc = getbufvar(a:b, '&fileencoding')
  let l:enc = empty(l:enc) ? &encoding : l:enc
  let l:wide = l:enc =~# '^\%(ucs\|utf-16\|utf-32\)'
  let l:bytes = l:wide ? '' : l:enc ==# &encoding ? a:text : iconv(a:text, &encoding, l:enc)
  if empty(l:bytes) && !getbufvar(a:b, '&modified') && filereadable(a:path)
    return join(readfile(a:path, 'b'), "\n")
  endif
  return (getbufvar(a:b, '&bomb') && l:enc ==# 'utf-8' ? "\xef\xbb\xbf" : '') . l:bytes
endfunction

function! s:location(item, preview) abort
  let l:b = a:item.bufnr
  let l:path = get(a:item.user_data, 'cv_path', '')
  if empty(l:path) || a:item.lnum <= 0
    return {'error': 'No source location'}
  endif
  " The same file under another name is fine: Vim puts the real path in place of
  " a symbolic link.
  if l:b <= 0 || !bufexists(l:b) || (fnamemodify(bufname(l:b), ':p') !=# l:path
        \ && resolve(fnamemodify(bufname(l:b), ':p')) !=# resolve(l:path))
    return {'error': 'Stale buffer: ' . l:path}
  endif
  let l:loaded = bufloaded(l:b)
  if !l:loaded && (!filereadable(l:path) || getftype(resolve(l:path)) !=# 'file')
    return {'error': 'Source unavailable: ' . l:path}
  endif
  let l:n = a:item.lnum
  let l:radius = min([50, max([0, get(cavim#config(), 'qf_context', 3)])])
  let l:first = max([1, l:n - l:radius])
  let l:last = l:n + l:radius
  let l:hash = a:preview ? get(a:item.user_data, 'cv_sha', '') : ''
  let l:label = l:loaded ? (getbufvar(l:b, '&modified') ? 'unsaved buffer' : 'buffer') : 'disk'
  try
    if l:loaded
      let l:lines = getbufline(l:b, l:first, l:last)
      if !empty(l:hash)
        let l:eol = getbufvar(l:b, '&fileformat') ==# 'dos' ? "\r\n" : "\n"
        let l:bytes = s:encoded(l:b, l:path, join(getbufline(l:b, 1, '$'), l:eol) . (getbufvar(l:b, '&endofline') ? l:eol : ''))
      endif
    else
      let l:raw = empty(l:hash) ? readfile(l:path, '', l:last) : readfile(l:path, 'b')
      if !empty(l:hash)
        let l:bytes = join(l:raw, "\n")
      endif
      if !empty(l:hash) && !empty(l:raw) && l:raw[-1] ==# ''
        call remove(l:raw, -1)
      endif
      let l:lines = cavim#lsp#decode(map(l:raw[l:first-1 : l:last-1], 'substitute(v:val, "\r$", "", "")'))
    endif
  catch /^Vim/
    return {'error': 'Source unavailable: ' . l:path}
  endtry
  if len(l:lines) <= l:n - l:first
    return {'error': 'Reported line outside current source: ' . l:path . ':' . l:n}
  endif
  if !empty(l:hash)
    let l:label .= sha256(l:bytes) ==# l:hash ? ' / matches run input' : ' / differs from run input'
  elseif a:item.user_data.cv_source !=# 'Lint'
    let l:label .= ' / run version unknown'
  endif
  let l:out = [printf('%s:%d:%d  [%s]', l:path, l:n, a:item.col, l:label)]
  for l:line in l:lines
    call add(l:out, printf('%s %5d  %s', l:first == l:n ? '>' : ' ', l:first, l:line))
    let l:first += 1
  endfor
  return {'lines': l:out}
endfunction

function! cavim#qf#preview() abort
  let l:was_open = cavim#qf#visible()
  call cavim#qf#close()
  if l:was_open | return | endif
  let l:i = s:entry()
  if empty(l:i) | return | endif
  call cavim#eda#close_detail()
  let l:loc = s:location(l:i, 1)
  let l:lines = has_key(l:loc, 'error') ? [l:loc.error] : l:loc.lines
  let l:ud = l:i.user_data
  let l:lines += ['', 'Original message'] + get(l:ud, 'cv_original', get(l:ud, 'cv_detail', split(l:i.text, "\n", 1)))
  " Above the list, or over the half of a high one without the cursor.
  let l:row = win_screenpos(0)[0]
  let l:place = l:row > 12 ? {'line': l:row - 1, 'col': 1, 'pos': 'botleft', 'maxheight': l:row - 4}
        \ : extend({'col': 1, 'maxheight': max([4, &lines / 2 - 3])}, l:row + winline() > &lines / 2
        \ ? {'line': 1, 'pos': 'topleft'} : {'line': &lines - 1, 'pos': 'botleft'})
  let s:popup = popup_create(l:lines, extend({'title': printf(' %s / %s / %s ', l:ud.cv_source,
        \ l:ud.cv_category, s:severity(l:i)), 'border': [], 'padding': [0,1,0,1],
        \ 'highlight': 'Normal', 'wrap': 1, 'moved': 'any', 'scrollbar': 1,
        \ 'maxwidth': max([20, &columns - 6])}, l:place))
endfunction

function! cavim#qf#jump() abort
  let l:i = s:entry()
  if empty(l:i) | return | endif
  call cavim#qf#close()
  let l:loc = s:location(l:i, 0)
  if has_key(l:loc, 'error')
    call cavim#ui#warn(l:loc.error)
    return
  endif
  execute 'cc ' . line('.')
endfunction

function! cavim#qf#open() abort
  " An older report below would leave the list and the source little room.
  call cavim#ui#close_preview()
  " Avoid EditorConfig expanding <afile> for the anonymous quickfix buffer.
  let l:ignore = &eventignore
  try
    set eventignore+=BufNew
    " (Its "[Quickfix List] 5 lines" and the caller's result would wait for a key.)
    " As high as the list, up to Vim's ten lines.
    execute 'silent botright copen' max([3, min([10, getqflist({'size': 0}).size])])
  finally
    let &eventignore = l:ignore
  endtry
endfunction
