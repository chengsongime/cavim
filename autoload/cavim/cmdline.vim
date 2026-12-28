" Lowercase command names (REVIEW item 22).
"
" Vim user commands must start with an uppercase letter, and abbreviations
" do not expand after a range (:'<,'>cvformat).  So the ':' command line takes
" over three keys, only while the line is one of ours:
"   <Tab>/<S-Tab>  complete the lowercase name (a popup above the command line
"                  lists several candidates, '>' marks the current one), then
"                  its arguments, asking Vim with the real command name;
"   <CR>           swaps the lowercase name for the real command just before it
"                  runs; the history keeps what was typed.  <kEnter> and <C-J>
"                  do the same, and <CR> in the command-line window (q:).
" Anything else (:se<Tab>, :e file<Tab>, /search) goes to Vim's own handling.
" Option lowercase_commands = 0 leaves the keys alone; a key the user already
" mapped on the command line is not taken (:CvInfo says so).

if exists('g:autoloaded_cavim_cmdline')
  finish
endif
let g:autoloaded_cavim_cmdline = 1

" The real name of each lowercase one.  Names whose command is not defined (yet)
" are ignored.  s:names are the ones to list: not :cv itself, which every other
" name starts with, and not the names of before 2026-12-24 (s:old: old -> new).
let s:canon = {'cv': 'Cv'}
let s:old = {}
for s:c in cavim#commands#names()
  let s:canon[tolower(s:c)] = s:c
endfor
let s:names = sort(filter(keys(s:canon), 'v:val !=# "cv"'))
for [s:c, s:to] in items(cavim#commands#old())
  let s:canon[tolower(s:c)] = s:c
  let s:old[tolower(s:c)] = tolower(s:to)
endfor

" [1] range  [2] lowercase word  [3] rest (bang / arguments)
let s:pat = '\C^\(\%([.$%]\|''.\|\d\+\|[-+,;]\|/[^/]*/\|?[^?]*?\|\s\)*\)\(\l\+\)\(\%([! ].*\)\=\)$'
let s:st = {}
let s:pop = 0
let s:hist_fix = []
let s:mapped = []
let s:skipped = []

function! s:parse(line) abort
  let l:m = matchlist(a:line, s:pat)
  return empty(l:m) ? [] : l:m[1:3]
endfunction

function! s:ours(word) abort
  return has_key(s:canon, a:word) && exists(':' . s:canon[a:word]) == 2
endfunction

" The key that asks Vim for its own completion in direction dir.  Where a
" command has none, Vim inserts 'wildchar' as it is: a tab, not our key for it.
function! s:native(dir) abort
  if a:dir > 0 && getcmdtype() ==# ':' && exists('*getcompletiontype')
    let l:line = strpart(getcmdline(), 0, getcmdpos() - 1)
    if getcompletiontype(l:line) ==# '' && !empty(fullcommand(l:line)) && empty(getcompletion(l:line, 'cmdline'))
      return "\<Tab>"
    endif
  endif
  let l:k = nr2char(&wildcharm)
  return a:dir > 0 ? l:k : (wildmenumode() ? "\<C-P>" : l:k . "\<C-P>\<C-P>")
endfunction

function! s:close() abort
  if s:pop
    call popup_close(s:pop)
    let s:pop = 0
  endif
endfunction

" Lines of the candidate popup ('>' marks the current candidate), [] for one.
function! cavim#cmdline#popup_lines() abort
  if empty(s:st) || len(s:st.c) < 2
    return []
  endif
  return map(copy(s:st.c), {i, v -> (i == s:st.i ? '> ' : '  ') . v})
endfunction

function! s:show(...) abort
  call s:close()
  let l:items = cavim#cmdline#popup_lines()
  if empty(l:items)
    return
  endif
  " Above the command line, and never over it: a long list scrolls.
  let l:room = max([1, &lines - &cmdheight])
  let l:rows = min([len(l:items), l:room])
  let s:pop = popup_create(l:items, {'line': l:room - l:rows + 1, 'maxheight': l:rows,
        \ 'firstline': max([1, min([s:st.i + 1 - l:rows / 2, len(l:items) - l:rows + 1])]),
        \ 'scrollbar': len(l:items) > l:rows,
        \ 'col': 1 + strdisplaywidth(':' . s:st.head), 'highlight': 'Pmenu',
        \ 'padding': [0, 1, 0, 0], 'zindex': 300})
  redraw
endfunction

" Popup window id (0: none), for tests.
function! cavim#cmdline#popup() abort
  return s:pop
endfunction

" Candidates for the word being completed, as [head, candidates], or [].
function! s:candidates(line) abort
  let l:p = s:parse(a:line)
  if empty(l:p)
    return []
  endif
  let [l:range, l:word, l:rest] = l:p
  if l:rest ==# ''
    " the command name itself; Vim's own commands with that start stay listed
    let l:ours = filter(copy(s:names), {_, v -> stridx(v, l:word) == 0 && s:ours(v)})
    if empty(l:ours)
      " An old name completes to the new one, unless Vim has a command there.
      if !empty(filter(getcompletion(l:word, 'command'), {_, v -> stridx(v, l:word) == 0}))
        return []
      endif
      let l:to = map(filter(items(s:old), {_, v -> stridx(v[0], l:word) == 0 && s:ours(v[1])}), 'v:val[1]')
      return empty(l:to) ? [] : [l:range, uniq(sort(l:to))]
    endif
    " (With 'ignorecase' Vim lists our commands' real names too.)
    let l:vim = filter(getcompletion(l:word, 'command'), {_, v -> stridx(v, l:word) == 0})
    return [l:range, uniq(sort(l:vim + l:ours))]
  endif
  if !s:ours(l:word) || l:rest !~# ' '
    return []
  endif
  " an argument (a blank after a backslash belongs to it): ask Vim with the
  " real command name
  let l:real = l:range . s:canon[l:word] . l:rest
  let l:c = cavim#cmdline#as_typed(getcompletiontype(l:real), getcompletion(l:real, 'cmdline'))
  return empty(l:c) ? [] : [matchstr(a:line, '^\%(\\.\|[^\\]\)*\s'), l:c]
endfunction

" The candidates getcompletion() gives for an argument of this type, as they
" are typed: file names escaped, with the $ or ~ that starts a variable or user.
function! cavim#cmdline#as_typed(type, candidates) abort
  let l:sign = get({'environment': '$', 'user': '~'}, a:type, '')
  if l:sign !=# ''
    return map(copy(a:candidates), 'l:sign . v:val')
  endif
  return a:type =~# '^\%(file\|dir\)' ? map(copy(a:candidates), 'fnameescape(v:val)') : a:candidates
endfunction

function! cavim#cmdline#tab(dir) abort
  let l:line = getcmdline()
  if getcmdtype() !=# ':' || getcmdpos() != len(l:line) + 1
    return s:native(a:dir)
  endif
  if !empty(s:st) && l:line ==# s:st.shown
    let s:st.i = (s:st.i + a:dir + len(s:st.c)) % len(s:st.c)
  else
    let s:st = {}
    let l:r = s:candidates(l:line)
    if empty(l:r)
      " Vim does not know our lowercase names.
      let l:p = s:parse(l:line)
      return !empty(l:p) && s:ours(l:p[1]) ? '' : s:native(a:dir)
    endif
    let s:st = {'head': l:r[0], 'c': l:r[1], 'i': a:dir > 0 ? 0 : len(l:r[1]) - 1}
  endif
  let s:st.shown = s:st.head . s:st.c[s:st.i]
  call setcmdline(s:st.shown)
  " the popup needs a redraw, which an <expr> mapping may not do
  call timer_start(0, function('s:show'))
  if len(s:st.c) == 1
    " Nothing to cycle through: the next <Tab> goes on from here (into the
    " directory just completed).
    let s:st = {}
    call s:close()
  endif
  return ''
endfunction

" The command line with our lowercase name replaced by the real one, or the
" line unchanged.
function! cavim#cmdline#translate(line) abort
  let l:p = s:parse(a:line)
  if empty(l:p) || !s:ours(l:p[1])
    return a:line
  endif
  return l:p[0] . s:canon[l:p[1]] . l:p[2]
endfunction

" What <CR> runs for line: the same, or the message for a cv name there is not.
function! cavim#cmdline#line(line) abort
  let l:p = s:parse(a:line)
  if !empty(l:p) && l:p[1] =~# '^cv.' && !has_key(s:canon, l:p[1]) && !exists(':' . l:p[1])
    return 'call cavim#cmdline#unknown(' . string(l:p[1]) . ')'
  endif
  return cavim#cmdline#translate(a:line)
endfunction

" A name of ours that is none: the ones it may have been.  What is a code action
" (AutoInst, AutoArg, AutoFF) is looked for as a command too.
function! cavim#cmdline#unknown(word) abort
  let l:near = a:word =~# '^cvauto\%(ff\|inst\|arg\|func\)' ? ['cvaction'] : []
  let l:names = filter(copy(s:names), 's:ours(v:val)')
  if empty(l:near)
    let l:near = uniq(matchfuzzy(copy(l:names), strpart(a:word, 2))[:2] + filter(copy(l:names), 'stridx(a:word, v:val) == 0'))
  endif
  let l:n = strlen(a:word)
  while empty(l:near) && l:n > 4
    let l:n -= 1
    let l:near = filter(copy(l:names), {_, v -> stridx(v, strpart(a:word, 0, l:n)) == 0})
  endwhile
  call cavim#ui#error('no command :' . a:word . (empty(l:near) ? '' : '; did you mean :' . join(l:near[:3], ', :') . '?') . '  (:cv lists all of them)')
endfunction

function! cavim#cmdline#enter() abort
  " a fix still pending from a command typed before Vim was idle
  call s:fix_history()
  if getcmdtype() ==# ':'
    let l:line = getcmdline()
    let l:real = cavim#cmdline#line(l:line)
    if l:real !=# l:line
      let s:hist_fix = [l:real, l:line]
      call setcmdline(l:real)
    endif
  endif
  return "\<CR>"
endfunction

" The history keeps what the user typed (lowercase), so :cv<Up> recalls it.
function! s:fix_history() abort
  if empty(s:hist_fix)
    return
  endif
  let [l:real, l:typed] = s:hist_fix
  let s:hist_fix = []
  if histget(':', -1) ==# l:real
    call histdel(':', -1)
    call histadd(':', l:typed)
  endif
endfunction

" The command-line window (q:): <CR> there runs the line it is on.
function! cavim#cmdline#cmdwin() abort
  for l:mode in ['n', 'i']
    for l:key in ['<CR>', '<kEnter>']
      if empty(maparg(l:key, l:mode))
        execute l:mode . 'noremap <buffer>' l:key '<Cmd>call cavim#cmdline#cmdwin_enter()<CR><CR>'
      endif
    endfor
  endfor
endfunction

function! cavim#cmdline#cmdwin_enter() abort
  let l:line = getline('.')
  let l:real = cavim#cmdline#line(l:line)
  if l:real !=# l:line
    let s:hist_fix = [l:real, l:line]
    call setline('.', l:real)
  endif
endfunction

function! cavim#cmdline#setup() abort
  let s:mapped = []
  let s:skipped = []
  if empty(get(cavim#config(), 'lowercase_commands', 1))
    return
  endif
  for [l:key, l:rhs] in [['<Tab>', 'cavim#cmdline#tab(1)'],
        \ ['<S-Tab>', 'cavim#cmdline#tab(-1)'], ['<CR>', 'cavim#cmdline#enter()']]
    let l:cur = maparg(l:key, 'c')
    if !empty(l:cur) && l:cur !~# '^cavim#cmdline#'
      call add(s:skipped, l:key)
      continue
    endif
    execute 'cnoremap <expr>' l:key l:rhs
    call add(s:mapped, l:key)
  endfor
  if empty(s:mapped)
    return
  endif
  " The other keys that run the line, unless they have a mapping.
  for l:key in index(s:mapped, '<CR>') >= 0 ? ['<kEnter>', '<C-J>'] : []
    if empty(maparg(l:key, 'c'))
      execute 'cnoremap <expr>' l:key 'cavim#cmdline#enter()'
    endif
  endfor
  if &wildcharm == 0
    set wildcharm=<C-Z>
  endif
  augroup cavim_cmdline
    autocmd!
    autocmd CmdlineEnter,CmdlineLeave : let s:st = {} | call s:close()
    autocmd CmdlineEnter : call s:fix_history()
    autocmd CmdlineChanged : if !empty(s:st) && getcmdline() !=# s:st.shown
          \ | let s:st = {} | call s:close() | endif
    autocmd SafeState * call s:fix_history()
    if index(s:mapped, '<CR>') >= 0
      autocmd CmdwinEnter : call cavim#cmdline#cmdwin()
    endif
  augroup END
endfunction

" One line for :CvInfo.
function! cavim#cmdline#status() abort
  if empty(get(cavim#config(), 'lowercase_commands', 1))
    return 'off (lowercase_commands = 0)'
  endif
  let l:s = empty(s:mapped) ? 'off' : 'on (' . join(s:mapped, ' ') . ')'
  if !empty(s:skipped)
    let l:s .= '; your own command-line mapping kept for ' . join(s:skipped, ' ')
          \ . (index(s:skipped, '<CR>') >= 0 ? ', so type the commands with a capital (e.g. :CvFormat)' : '')
  endif
  return l:s
endfunction
