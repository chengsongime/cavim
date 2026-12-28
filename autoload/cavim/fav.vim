" Signal favourites (REVIEW RTL-I).  :cvfav on a signal toggles it as a
" favourite of the instance the cursor is in (instance path as for :cvpath,
" so the same signal in two instances is two favourites).  :cvfavlist [filter]
" lists the project's favourites: <CR> jump, Y copy "path.signal", d remove,
" f filter, q close.
"
" Kept in the user's data directory, one file per project root (the
" lazyverilog.toml directory), never in the RTL: instance path, signal, file
" relative to the root, line and that line's text.  When the line moved the
" favourite is found again by its text, then by a declaration of the signal;
" when neither is there it is marked stale.

if exists('g:autoloaded_cavim_fav')
  finish
endif
let g:autoloaded_cavim_fav = 1

let s:list_name = 'CavimFavorites'
let s:keywords = split('always always_comb always_ff always_latch and assign begin bit case casez default else'
      \ . ' end endcase endgenerate endmodule for generate genvar if initial inout input int integer localparam'
      \ . ' logic module negedge not or output parameter posedge reg signed wire')

function! cavim#fav#dir() abort
  let l:d = get(cavim#config(), 'favorites_dir', '')
  if !empty(l:d)
    return expand(l:d)
  endif
  return (empty($XDG_DATA_HOME) ? expand('~/.local/share') : $XDG_DATA_HOME)
        \ . '/cavim/favorites'
endfunction

function! s:store_file(root) abort
  return cavim#fav#dir() . '/' . substitute(a:root, '[/\\:]', '%', 'g') . '.json'
endfunction

function! cavim#fav#load(root) abort
  let l:f = s:store_file(a:root)
  if !filereadable(l:f) && empty(get(cavim#config(), 'favorites_dir', ''))
    " Saved before the rename to Cavim; the next save goes to the new place.
    let l:f = fnamemodify(cavim#fav#dir(), ':h:h') . '/lazyverilog-gvim/favorites/' . fnamemodify(l:f, ':t')
  endif
  if !filereadable(l:f)
    return []
  endif
  try
    let l:d = json_decode(join(readfile(l:f), "\n"))
    if type(l:d) == v:t_dict
      return get(l:d, 'items', [])
    endif
    let l:why = 'not a list of favourites'
  catch
    let l:why = v:exception
  endtry
  " Cut short or edited by hand: out of the way, so that the next save does not
  " replace what can still be repaired.
  let l:bad = l:f . '.bad'
  let l:n = 1
  while !empty(getftype(l:bad))
    let l:n += 1
    let l:bad = l:f . '.bad' . l:n
  endwhile
  let s:in_the_way = rename(l:f, l:bad) == 0 ? '' : l:f
  call cavim#ui#warn('favourites: cannot read ' . l:f . ': ' . l:why
        \ . (empty(s:in_the_way) ? '. Kept as ' . l:bad : ''))
  return []
endfunction
let s:in_the_way = ''

" In one step: a full disk or a killed Vim leaves the old file.
function! s:save(root, items) abort
  let l:f = s:store_file(a:root)
  let l:new = l:f . '.' . getpid()
  try
    if s:in_the_way ==# l:f && filereadable(l:f)
      throw 'the damaged file is in the way'
    endif
    call mkdir(cavim#fav#dir(), 'p')
    if writefile([json_encode({'root': a:root, 'items': a:items})], l:new) == 0
          \ && rename(l:new, resolve(l:f)) == 0
      return 1
    endif
    let l:why = ''
  catch
    let l:why = ': ' . v:exception
  endtry
  call delete(l:new)
  call cavim#ui#error('favourites: not saved to ' . l:f . l:why)
  return 0
endfunction

" "path" is the instance the file was looked at as; a signal of another
" instance (a port, an interface) has its own full path.
function! s:key(item) abort
  return get(a:item, 'full', a:item.path . '.' . a:item.signal)
endfunction

function! s:word(item) abort
  return get(a:item, 'word', a:item.signal)
endfunction

function! s:root_of(path) abort
  return cavim#lint#project_root(a:path)
endfunction

function! s:rel(root, path) abort
  let l:p = fnamemodify(a:path, ':p')
  return stridx(l:p, a:root . '/') == 0 ? strpart(l:p, len(a:root) + 1) : l:p
endfunction

function! s:abs(root, file) abort
  return a:file =~# '^/' ? a:file : a:root . '/' . a:file
endfunction

" The signal at the cursor as [instance path, signal below it, its name], [].
function! s:signal() abort
  let l:s = cavim#instpath#signal('')
  if empty(l:s)
    return []
  endif
  " Without an elaboration any word could be meant for a signal.
  if has_key(l:s, 'guess') && index(s:keywords, l:s.word) >= 0
    call cavim#ui#warn('cvfav: put the cursor on a signal name')
    return []
  endif
  " All bits of it: cvfav on another use finds the same favourite.
  let l:path = substitute(l:s.path, '\%(\[[^]]*\]\)\+$', '', '')
  return [l:s.instance, l:path, l:s.word]
endfunction

" :cvfav
function! cavim#fav#toggle() abort
  let l:s = s:signal()
  if empty(l:s)
    return
  endif
  let [l:path, l:key, l:word] = l:s
  let l:root = s:root_of(expand('%:p'))
  let l:items = cavim#fav#load(l:root)
  let l:at = index(map(copy(l:items), 's:key(v:val)'), l:key)
  let l:removed = l:at >= 0
  if l:removed
    call remove(l:items, l:at)
  else
    let l:below = stridx(l:key, l:path . '.') == 0
    let l:item = {'path': l:path, 'signal': l:below ? strpart(l:key, len(l:path) + 1) : l:word,
          \ 'file': s:rel(l:root, expand('%:p')), 'line': line('.'), 'text': trim(getline('.')), 'stale': 0}
    if !l:below
      let l:item.full = l:key
    endif
    if l:item.signal !=# l:word
      let l:item.word = l:word
    endif
    call add(l:items, l:item)
  endif
  if s:save(l:root, l:items)
    call cavim#ui#echo('Favourite ' . (l:removed ? 'removed' : 'added') . ': ' . l:key, 'None')
  endif
  call s:refresh_list(l:root)
endfunction

" Line of item in lines (1-based), or 0: the same line text (nearest to the
" old line), else a declaration of the signal.
function! cavim#fav#locate(lines, item) abort
  let l:old = get(a:item, 'line', 1)
  if trim(get(a:lines, l:old - 1, '')) ==# a:item.text
    return l:old
  endif
  let l:best = 0
  for l:i in range(len(a:lines))
    if trim(a:lines[l:i]) ==# a:item.text && (l:best == 0 || abs(l:i + 1 - l:old) < abs(l:best - l:old))
      let l:best = l:i + 1
    endif
  endfor
  if l:best > 0
    return l:best
  endif
  let l:decl = '^\s*\%(\%(input\|output\|inout\|wire\|reg\|logic\|bit\|var\|integer\|int\|tri\)\>.*\)\<'
        \ . s:word(a:item) . '\>'
  for l:i in range(len(a:lines))
    if a:lines[l:i] =~# l:decl
      return l:i + 1
    endif
  endfor
  return 0
endfunction

" Re-find every item in its file (buffer text when loaded); returns 1 when
" anything changed.
function! s:revalidate(root, items) abort
  let l:changed = 0
  for l:it in a:items
    let l:f = s:abs(a:root, l:it.file)
    let l:b = cavim#lsp#file_bufnr(l:f)
    let l:lines = l:b > 0 && bufloaded(l:b) ? getbufline(l:b, 1, '$')
          \ : cavim#lsp#file_lines(l:f)
    let l:n = cavim#fav#locate(l:lines, l:it)
    let l:new = l:n > 0 ? {'line': l:n, 'text': trim(l:lines[l:n - 1]), 'stale': 0} : {'stale': 1}
    for [l:k, l:v] in items(l:new)
      if get(l:it, l:k, v:null) != l:v
        let l:it[l:k] = l:v
        let l:changed = 1
      endif
    endfor
  endfor
  return l:changed
endfunction

" :cvfavlist [filter]
function! cavim#fav#list(filter) abort
  let l:root = s:root_of(empty(expand('%:p')) ? getcwd() . '/x' : expand('%:p'))
  if bufname('%') ==# s:list_name
    let l:root = b:cavim_favs.root
  endif
  let l:bnr = cavim#ui#scratch_buffer(s:list_name)
  call setbufvar(l:bnr, 'cavim_favs', {'root': l:root, 'filter': a:filter, 'shown': []})
  if cavim#ui#window_for_buffer(l:bnr) < 0
    let l:from = win_getid()
    call cavim#ui#show_in_split(l:bnr, 'botright')
    execute 'resize' min([12, max([5, len(cavim#fav#load(l:root)) + 3])])
    call setbufvar(l:bnr, 'cavim_favs_from', l:from)
  else
    call win_gotoid(cavim#ui#window_for_buffer(l:bnr))
  endif
  for [l:k, l:cmd] in [['<CR>', 'jump()'], ['<2-LeftMouse>', 'jump()'], ['Y', 'yank()'], ['d', 'remove()'],
        \ ['f', 'filter()'], ['q', 'close()']]
    execute 'nnoremap <buffer> <silent>' l:k ':call cavim#fav#' . l:cmd . '<CR>'
  endfor
  call s:render(l:bnr)
endfunction

function! s:refresh_list(root) abort
  let l:bnr = cavim#ui#find_buffer(s:list_name)
  if l:bnr > 0 && get(getbufvar(l:bnr, 'cavim_favs', {}), 'root', '') ==# a:root
    call s:render(l:bnr)
  endif
endfunction

function! s:render(bnr) abort
  let l:st = getbufvar(a:bnr, 'cavim_favs')
  let l:items = cavim#fav#load(l:st.root)
  if s:revalidate(l:st.root, l:items)
    call s:save(l:st.root, l:items)
  endif
  let l:st.shown = []
  let l:rows = []
  for l:i in range(len(l:items))
    let l:it = l:items[l:i]
    let l:text = s:key(l:it) . "\t" . l:it.file . ':' . l:it.line
    if l:st.filter ==# '' || stridx(tolower(l:text), tolower(l:st.filter)) >= 0
      call add(l:st.shown, l:i)
      call add(l:rows, [s:key(l:it), l:it.file . ':' . l:it.line . (get(l:it, 'stale', 0) ? '  [stale]' : '')])
    endif
  endfor
  let l:w = max([10] + map(copy(l:rows), 'strdisplaywidth(v:val[0])'))
  let l:lines = ['Favourites: ' . fnamemodify(l:st.root, ':~')
        \ . (l:st.filter ==# '' ? '' : '   filter: ' . l:st.filter),
        \ 'Keys: [Enter] jump  [Y] copy  [d] remove  [f] filter  [q] close']
        \ + (empty(l:rows) ? ['  (none' . (l:st.filter ==# '' ? '; :cvfav on a signal adds one)' : ' match)')] : [])
        \ + map(l:rows, 'printf("  %-*s  %s", l:w, v:val[0], v:val[1])')
  call cavim#ui#set_lines(a:bnr, l:lines)
  let l:win = cavim#ui#window_for_buffer(a:bnr)
  if l:win > 0
    call cavim#ui#define_highlights()
    call cavim#ui#clear_matches(l:win)
    call cavim#ui#match_line(l:win, 1, 'CavimRtlTreeTitle')
    call cavim#ui#match_line(l:win, 2, 'CavimKeyGuide')
    for l:i in range(len(l:lines))
      if l:lines[l:i] =~# '\[stale\]$'
        call cavim#ui#match_line(l:win, l:i + 1, 'CavimInterfaceDim')
      endif
    endfor
  endif
endfunction

" Item under the cursor in the list: [root, items, index] or [] off the rows.
function! s:current() abort
  let l:st = get(b:, 'cavim_favs', {})
  let l:r = line('.') - 3
  if empty(l:st) || l:r < 0 || l:r >= len(l:st.shown)
    return []
  endif
  return [l:st.root, cavim#fav#load(l:st.root), l:st.shown[l:r]]
endfunction

function! cavim#fav#yank() abort
  let l:c = s:current()
  if !empty(l:c)
    call cavim#instpath#copy(s:key(l:c[1][l:c[2]]))
  endif
endfunction

function! cavim#fav#remove() abort
  let l:c = s:current()
  if empty(l:c)
    return
  endif
  let [l:root, l:items, l:i] = l:c
  let l:key = s:key(remove(l:items, l:i))
  call s:save(l:root, l:items)
  call s:render(bufnr('%'))
  call cavim#ui#echo('Favourite removed: ' . l:key, 'None')
endfunction

function! cavim#fav#filter() abort
  let b:cavim_favs.filter = cavim#ui#input('Filter favourites: ', b:cavim_favs.filter)
  call s:render(bufnr('%'))
endfunction

function! cavim#fav#close() abort
  if bufname('%') ==# s:list_name
    close!
  endif
endfunction

" <CR>: open the file in the window :cvfavlist was opened from (or another
" one), at the signal; that window then knows its instance path.
function! cavim#fav#jump() abort
  let l:c = s:current()
  if empty(l:c)
    return
  endif
  let [l:root, l:items, l:i] = l:c
  let l:it = l:items[l:i]
  let l:list = win_getid()
  let l:target = get(b:, 'cavim_favs_from', -1)
  if win_id2win(l:target) == 0 || l:target == l:list
    let l:target = win_getid(winnr('#'))
  endif
  if win_id2win(l:target) == 0 || l:target == l:list
    aboveleft new
  else
    call win_gotoid(l:target)
  endif
  call setbufvar(cavim#ui#find_buffer(s:list_name), 'cavim_favs_from', win_getid())
  call cavim#ui#open_file(s:abs(l:root, l:it.file), 'edit')
  let l:n = cavim#fav#locate(getline(1, '$'), l:it)
  if l:n == 0
    call cavim#ui#warn('favourite ' . s:key(l:it) . ' not found in ' . l:it.file . ': marked stale')
    let l:it.stale = 1
    call s:save(l:root, l:items)
    call s:refresh_list(l:root)
    return
  endif
  call cursor(l:n, 1)
  call search('\C\<' . s:word(l:it) . '\>', 'cW', l:n)
  normal! zv
  call cavim#instpath#remember(win_getid(), bufnr('%'),
        \ cavim#instpath#cursor_module(), l:it.path)
  if l:n != l:it.line || get(l:it, 'stale', 0)
    let l:it.line = l:n
    let l:it.text = trim(getline(l:n))
    let l:it.stale = 0
    call s:save(l:root, l:items)
    call s:refresh_list(l:root)
  endif
endfunction
