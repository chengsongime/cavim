" Read-only, per-window location list. Keep the HDL window active for :lnext
" and follow-up queries, without replacing the user's project quickfix list.
" The server's row markers, explained in the list title: only the ones the
" rows use, so a plain driver list keeps a short title.
let s:markers = [
      \ ['R', '[REG] register'],
      \ ['C', '[candidate] complex expression, may not depend'],
      \ ['S', '[seen] listed above, not followed again'],
      \ ]

function! s:legend(result, below, partly, out) abort
  let l:used = map(filter(copy(s:markers), 'stridx(a:result.marks, v:val[0]) >= 0'), 'v:val[1]')
  return '  (' . join((empty(a:out) ? [] : [a:out]) + (empty(a:below) ? [] : ['names below ' . a:below . (a:partly ? ', others in full' : '')]) + ['IN/OUT n = direction, hops from the signal'] + l:used, '; ') . ')'
endfunction

" Where not all names have a long path in common, one row goes up into a testbench:
" the part of the path a:path that shortens the rows most, or '' when they are short.
function! s:best_prefix(rows, path) abort
  let l:best = ['', 0]
  if max(map(a:rows[: s:portion - 1], 'len(v:val[2])')) <= 90
    return ''
  endif
  let l:at = stridx(a:path, '.')
  while l:at >= 0
    let l:prefix = strpart(a:path, 0, l:at + 1)
    if count(l:prefix, '.') > 1 && len(l:prefix) >= 20
      let l:saved = 0
      for l:row in a:rows[: s:portion - 1]
        let l:saved += count(l:row[2], l:prefix) * len(l:prefix)
      endfor
      if l:saved > l:best[1]
        let l:best = [l:prefix, l:saved]
      endif
    endif
    let l:at = stridx(a:path, '.', l:at + 1)
  endwhile
  return l:best[0]
endfunction

" A cone has up to 4,096 rows: the first ones are shown at once, the rest
" follows a portion at a time while Vim is idle.
let s:portion = 400

function! s:items(rows, bufs, common) abort
  if empty(a:common)
    return map(a:rows, {_, v -> {'bufnr': a:bufs[v[0]], 'lnum': v[1], 'text': v[2]}})
  endif
  let l:pat = '\C\%(IN \d\+  \|OUT \d\+  \| <- \| -> \)\zs\V' . escape(a:common, '\')
  " That takes 0.2 ms a row.  A row has two names, one before and one behind the
  " arrow; the text alone is found ten times as fast where nothing else has it.
  let l:plain = '\C\V' . escape(a:common, '\')
  return map(a:rows, {_, v -> {'bufnr': a:bufs[v[0]], 'lnum': v[1],
        \ 'text': substitute(v[2], count(v[2], a:common) > count(v[2], '  ' . a:common) + count(v[2], '- ' . a:common)
        \ + count(v[2], '> ' . a:common) ? l:pat : l:plain, '', 'g')}})
endfunction

function! s:more(winid, id, rows, bufs, common, timer) abort
  if win_id2win(a:winid) == 0 && empty(getwininfo(a:winid)) || getloclist(a:winid, {'id': a:id}).id != a:id
    return
  endif
  call setloclist(a:winid, [], 'a', {'id': a:id, 'items': s:items(remove(a:rows, 0, min([s:portion, len(a:rows)]) - 1), a:bufs, a:common)})
  if !empty(a:rows)
    call timer_start(1, function('s:more', [a:winid, a:id, a:rows, a:bufs, a:common]))
  endif
endfunction

function! cavim#trace#run(mode, arg) abort
  if !get(b:, 'cavim_rtltree', 0)
    return s:run(a:mode, a:arg)
  endif
  " From the tree: the list belongs to the source window, where its jumps go.
  let l:tree = win_getid()
  let l:source = get(b:, 'cavim_rtltree_source_winid', -1)
  if stridx(a:arg, '.') < 0
    call cavim#ui#warn('Trace: specify top.instance.signal, or run it in the source window')
  elseif !win_gotoid(l:source)
    call cavim#ui#warn('Trace: no source window')
  else
    call s:run(a:mode, a:arg)
    call win_gotoid(l:tree)
  endif
endfunction

function! s:run(mode, arg) abort
  let l:path = get(cavim#instpath#signal(a:arg), 'path', '')
  if empty(l:path)
    return
  endif
  let l:r = cavim#lsp#execute('lazyverilog.signalTrace',
        \ [cavim#lsp#buffer_uri(), l:path, a:mode, 'compact'])
  let l:answer = l:r.ok && type(l:r.result) == v:t_dict ? l:r.result : {}
  if !has_key(l:answer, 'files') && !has_key(l:answer, 'missing')
    call cavim#ui#error('Trace: no elaborated design for ' . l:path . (!l:r.ok ? ': ' . l:r.error
          \ : has_key(l:answer, 'error') ? ': ' . l:answer.error
          \ : cavim#lsp#has_command('signalTrace') ? '' : ' (the server is older than this plugin)'))
    return
  endif
  if has_key(l:answer, 'missing')
    " Not in the elaborated design: say which part is missing (#10).
    call setloclist(0, [], ' ', {'title': 'Cv' . toupper(a:mode[0]) . a:mode[1:] . ' ' . l:path, 'items': []})
    lclose
    call cavim#ui#error(empty(l:answer.nearest)
          \ ? printf("Trace: no top module '%s' in this project", matchstr(l:path, '^[^.]*'))
          \ : has_key(l:answer, 'range')
          \ ? printf("Trace: '%s' is out of range, '%s' is declared %s", l:answer.missing, l:answer.nearest, l:answer.range)
          \ : printf("Trace: no '%s' in the elaborated design; '%s' exists, the next name is wrong",
          \ l:answer.missing, l:answer.nearest),
          \ empty(l:answer.nearest) || has_key(l:answer, 'range') ? ''
          \ : printf("Trace: no '%s' in '%s'", l:answer.missing[stridx(l:answer.missing, l:answer.nearest) == 0 ? len(l:answer.nearest) + 1 : 0 :], l:answer.nearest))
    return
  endif
  let l:title = 'Cv' . toupper(a:mode[0]) . a:mode[1:] . ' ' . l:path . (l:r.result.partial ? ' [partial]' : '')
  let l:rows = l:r.result.rows
  " Paths of several instances that every name starts with: once, in the title,
  " where they are long enough to push the rest out of a terminal of 100 columns.
  let l:common = get(l:r.result, 'common', '')
  let l:common = count(l:common, '.') > 1 && len(l:common) >= 20 ? l:common : ''
  let l:partly = empty(l:common)
  if l:partly
    let l:common = s:best_prefix(l:rows, l:path)
  endif
  let l:below = l:common[:-2]
  if stridx(l:path, l:common) == 0
    let l:below = matchstr(l:below, '[^.]*$')
  endif
  let l:bufs = map(copy(l:r.result.files), 'empty(v:val) ? 0 : bufadd(cavim#lsp#fname_from_uri(v:val))')
  " Behind thousands of IN rows nobody finds the others.
  let l:out = match(map(copy(l:rows), 'v:val[2]'), '^OUT') + 1
  let l:out = l:out > 10 ? 'OUT from row ' . l:out : ''
  let l:items = empty(l:rows) ? [] : s:items(remove(l:rows, 0, min([s:portion, len(l:rows)]) - 1), l:bufs, l:common)
  call setloclist(0, [], ' ', {'title': l:title . (empty(l:items) ? '' : s:legend(l:r.result, l:below, l:partly, l:out)), 'items': l:items})
  if empty(l:items)
    lclose
    call cavim#ui#warn(l:title . ': no matching edges')
    return
  endif
  let l:source = win_getid()
  " As in impact.vim, EditorConfig cannot expand <afile> on the
  " anonymous location list. Keep the source and its instance context.
  let l:ignore = &eventignore
  try
    set eventignore+=BufNew
    execute 'silent botright ' . min([10, len(l:items)]) . 'lopen'
  finally
    let &eventignore = l:ignore
  endtry
  call win_gotoid(l:source)
  if !empty(l:rows)
    call timer_start(1, function('s:more', [l:source, getloclist(0, {'id': 0}).id, l:rows, l:bufs, l:common]))
  endif
  " The title is cut at the edge of the window: what helps to read the rows here too.
  let l:notes = empty(l:out) ? [] : [l:out]
  if stridx(l:r.result.marks, 'C') >= 0
    call add(l:notes, '[candidate] = may not depend on it')
  endif
  if l:r.result.partial
    let l:cut = get(l:r.result, 'cut', '')
    call cavim#ui#warn(l:title . ': ' . join([empty(l:cut) ? 'incomplete elaboration (a missing module or an error)'
          \ : 'more than 4096 edges, ' . substitute(l:cut, ',', ' and ', '') . ' rows are cut'] + l:notes, '; '))
  elseif !empty(l:notes)
    call cavim#ui#result(l:title . ': ' . join(l:notes, '; '))
  endif
endfunction
