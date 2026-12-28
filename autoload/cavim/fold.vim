" Server-driven folding — port of the Neovim plugin's `folding = true`
" (folds of the server's textDocument/foldingRange).
"
" The levels are fetched after the buffer attaches and again (debounced) after
" each change, without waiting for the reply: a level per line,
" b:cavim_fold_levels.  Vim reads it once through 'foldexpr' and
" 'foldmethod' goes back to "manual", which keeps the folds: while the text
" changes Vim moves them by itself and evaluates nothing.  With "expr" left on,
" undoing a :%s of 6000 lines took 18 s.  zM/za/zo work on SystemVerilog
" blocks and the user's open/closed folds survive edits.

if exists('g:autoloaded_cavim_fold')
  finish
endif
let g:autoloaded_cavim_fold = 1

let s:timers = {}
let s:touched = {}
" Number of the latest request per buffer: an older reply is dropped.
let s:asked = {}
" Also marks the windows whose folds are ours.
let s:expr = 'b:cavim_fold_levels[v:lnum]'

function! cavim#fold#enabled() abort
  return !empty(get(cavim#config(), 'folding', 1))
endfunction

" Window options for the current window showing a Cavim buffer.  A modeline,
" or the user, may set another 'foldmethod' afterwards: then hands off.
function! cavim#fold#setup_window() abort
  if &l:foldexpr !=# s:expr
    if !cavim#fold#enabled()
      return
    endif
    setlocal foldmethod=manual
    let &l:foldexpr = s:expr
    " Start fully open, like the Neovim plugin; zM closes everything.
    setlocal foldlevel=99
  endif
  if !exists('b:cavim_fold_tick')
    return
  elseif b:cavim_fold_tick == b:changedtick
    call s:update(0)
  else
    call cavim#fold#schedule(bufnr('%'))
  endif
endfunction

" Buffer hooks: refresh after edits (debounced).
function! cavim#fold#attach(bnr) abort
  if !cavim#fold#enabled() || getbufvar(a:bnr, 'cavim_fold_attached', 0)
    return
  endif
  call setbufvar(a:bnr, 'cavim_fold_attached', 1)
  execute 'augroup cavim_fold_' . a:bnr
  autocmd!
  execute 'autocmd TextChanged,InsertLeave <buffer=' . a:bnr . '> call cavim#fold#schedule(' . a:bnr . ')'
  augroup END
endfunction

" 300 ms after the last call.  ":g/x/normal A..." calls it once per line: only
" the time is noted then, the timer that is running looks at it.
function! cavim#fold#schedule(bnr) abort
  let s:touched[a:bnr] = reltime()
  if !has_key(s:timers, a:bnr)
    let s:timers[a:bnr] = timer_start(300, function('s:due', [a:bnr]))
  endif
endfunction

function! s:due(bnr, timer) abort
  let l:left = 300 - float2nr(reltimefloat(reltime(s:touched[a:bnr])) * 1000)
  if l:left > 5
    let s:timers[a:bnr] = timer_start(l:left, function('s:due', [a:bnr]))
    return
  endif
  call cavim#fold#request(a:bnr)
endfunction

" Fold levels (index = line number, 1-based; index 0 unused) from LSP
" FoldingRange[] (0-based, endLine inclusive).  A line that starts a range
" gets '>N' so adjacent sibling blocks stay separate folds.
function! cavim#fold#levels(ranges, nlines) abort
  return s:levels(a:ranges, a:nlines).levels
endfunction

" The answer of lazyverilog/foldLevels from FoldingRange[], for a server that
" does not know that request: the levels, the lines that start a range, and the
" lines to check with their levels.  Two events per range, then runs of equal
" levels: the work grows with the number of ranges, not of lines.
function! s:levels(ranges, nlines) abort
  let l:delta = {}
  let l:start = {}
  for l:r in a:ranges
    let l:s = get(l:r, 'startLine', -1) + 1
    let l:e = get(l:r, 'endLine', -1) + 1
    if l:s < 1 || l:e <= l:s || l:s > a:nlines
      continue
    endif
    let l:e = min([l:e, a:nlines])
    let l:delta[l:s] = get(l:delta, l:s, 0) + 1
    let l:delta[l:e + 1] = get(l:delta, l:e + 1, 0) - 1
    let l:start[l:s] = 1
  endfor
  let l:out = []
  let l:depth = 0
  let l:lines = []
  let l:want = []
  for l:l in sort(map(keys(l:delta), 'str2nr(v:val)'), 'n')
    call extend(l:out, repeat([l:depth], l:l - len(l:out)))
    let l:lines += [l:l - 1, l:l]
    let l:want += [l:depth, l:depth + l:delta[l:l]]
    let l:depth += l:delta[l:l]
    if has_key(l:start, l:l)
      call add(l:out, '>' . l:depth)
    endif
  endfor
  call extend(l:out, repeat([l:depth], a:nlines + 1 - len(l:out)))
  return {'count': len(a:ranges), 'levels': l:out, 'lines': l:lines, 'want': l:want,
        \ 'starts': sort(map(keys(l:start), 'str2nr(v:val)'), 'n')}
endfunction

" Send the buffer as it is now, then the request.  Pending listener
" notifications go first, or a late didChange could follow the request and
" the server would answer for the previous text.
function! s:params(bnr) abort
  if has_key(s:timers, a:bnr)
    call timer_stop(remove(s:timers, a:bnr))
  endif
  if !cavim#fold#enabled() || !bufloaded(a:bnr) || empty(cavim#lsp#server())
    return {}
  endif
  call listener_flush(a:bnr)
  let s:asked[a:bnr] = get(s:asked, a:bnr, 0) + 1
  return {'textDocument': {'uri': cavim#lsp#buffer_uri(a:bnr)}}
endfunction

" The request the server knows: another one than ours has only the standard's.
let s:method = 'lazyverilog/foldLevels'

function! s:unknown(error) abort
  if s:method =~# '^lazyverilog/' && type(a:error) == v:t_dict && get(a:error, 'code', 0) == -32601
    let s:method = 'textDocument/foldingRange'
    return 1
  endif
  return 0
endfunction

" Fetch the levels and bring the folds up to date when they arrive.
function! cavim#fold#request(bnr) abort
  let l:params = s:params(a:bnr)
  if !empty(l:params)
    call cavim#lsp#functions().rpc_a(s:method, l:params,
          \ function('s:reply', [a:bnr, s:asked[a:bnr], getbufvar(a:bnr, 'changedtick')]))
  endif
endfunction

function! s:reply(bnr, nr, tick, srv, result, error) abort
  if !bufloaded(a:bnr) || a:nr != s:asked[a:bnr]
    return
  elseif s:unknown(a:error)
    call cavim#fold#request(a:bnr)
    return
  elseif index([v:t_dict, v:t_list], type(a:result)) < 0
    return
  endif
  if getbufvar(a:bnr, 'changedtick') != a:tick
    " Edited since.  In Insert mode InsertLeave asks again.
    if mode() !~# '^[iR]' && !has_key(s:timers, a:bnr)
      call cavim#fold#schedule(a:bnr)
    endif
    return
  endif
  call cavim#fold#apply(a:bnr, a:result)
endfunction

" The same, waiting for the reply.  Returns the number of ranges.
function! cavim#fold#refresh(bnr) abort
  let l:params = s:params(a:bnr)
  if empty(l:params)
    return 0
  endif
  let l:reply = cavim#lsp#rpc(s:method, l:params, {'handleError': 0})
  if s:unknown(get(l:reply, 'error', {}))
    let l:reply = cavim#lsp#rpc(s:method, l:params, {'handleError': 0})
  endif
  let l:folds = get(l:reply, 'result', [])
  if index([v:t_dict, v:t_list], type(l:folds)) < 0
    return 0
  endif
  return cavim#fold#apply(a:bnr, l:folds)
endfunction

" Show the folds of the given levels or FoldingRange[] in every window of the
" buffer.  Returns the number of ranges.
function! cavim#fold#apply(bnr, folds) abort
  let l:new = type(a:folds) == v:t_dict ? a:folds : s:levels(a:folds, getbufinfo(a:bnr)[0].linecount)
  " Another number of folds: the lines to check would not show that Vim still
  " has one that is gone.
  let l:force = getbufvar(a:bnr, 'cavim_fold_count', 0) != l:new.count
  call setbufvar(a:bnr, 'cavim_fold_count', l:new.count)
  call setbufvar(a:bnr, 'cavim_fold_levels', l:new.levels)
  call setbufvar(a:bnr, 'cavim_fold_starts', l:new.starts)
  call setbufvar(a:bnr, 'cavim_fold_check', [l:new.lines, l:new.want])
  call setbufvar(a:bnr, 'cavim_fold_tick', getbufvar(a:bnr, 'changedtick'))
  for l:win in win_findbuf(a:bnr)
    call win_execute(l:win, 'call s:update(' . l:force . ')')
  endfor
  return l:new.count
endfunction

" Give the current window the folds of b:cavim_fold_levels, unless Vim has
" them already: usually true, as most edits leave the blocks as they are.
function! s:update(force) abort
  if &l:foldmethod !=# 'manual' || &l:foldexpr !=# s:expr
    return
  endif
  let l:enabled = &l:foldenable
  setlocal foldenable
  let [l:lines, l:want] = b:cavim_fold_check
  if a:force || map(copy(l:lines), 'foldlevel(v:val)') !=# l:want
    " The user's closed folds, at the lines where they are after the edit.
    let l:closed = filter(copy(b:cavim_fold_starts), 'foldclosed(v:val) == v:val')
    setlocal foldmethod=expr
    call foldlevel(1)      " evaluates every line now
    setlocal foldmethod=manual
    for l:c in l:closed
      if foldclosed(l:c) < 0
        execute l:c . 'foldclose'
      endif
    endfor
  endif
  let &l:foldenable = l:enabled
endfunction

" vim: tabstop=8 shiftwidth=2 softtabstop=2 noexpandtab
