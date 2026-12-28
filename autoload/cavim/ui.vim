" Cavim — shared UI helpers: messages, scratch buffers,
" preview windows, pickers (command-line based; gvim has no floating windows),
" and match-based highlighting.

if exists('g:autoloaded_cavim_ui')
  finish
endif
let g:autoloaded_cavim_ui = 1

" ---------------------------------------------------------------------------
" Messages
" ---------------------------------------------------------------------------

" Status line part " [E:1 W:2]" for the current buffer from yegappan/lsp
" (bundled $VIM/vimrc); empty without diagnostics or without the client.
" " [E:1 W:199 +500]": 500 more, which only :CvLint lists.  Before it " [syn]",
" the profile :CvProjectSwitch selected.
function! cavim#ui#status_diag() abort
  let l:profile = cavim#profile#status()
  let l:profile = empty(l:profile) ? '' : ' [' . l:profile . ']'
  try
    let l:c = lsp#lsp#ErrorCount()
  catch
    return l:profile
  endtry
  let l:out = []
  if get(l:c, 'Error', 0) > 0
    call add(l:out, 'E:' . l:c.Error)
  endif
  if get(l:c, 'Warn', 0) > 0
    call add(l:out, 'W:' . l:c.Warn)
  endif
  if get(b:, 'cavim_diag_left_out', 0) > 0
    call add(l:out, '+' . b:cavim_diag_left_out)
  endif
  return l:profile . (empty(l:out) ? '' : ' [' . join(l:out, ' ') . ']')
endfunction

" New diagnostics: Vim draws the status line of its own accord after a command,
" but not while one types.
function! cavim#ui#status_changed() abort
  if mode() =~# '^[iR]' && &statusline =~# 'status_diag'
    redrawstatus!
  endif
endfunction

" A second message of one command raises "Press ENTER": it takes the place of the
" first when that was one plain line (still in :messages); a warning waits.
let s:plain = 0
function! cavim#ui#echo(msg, ...) abort
  let l:hl = a:0 ? a:1 : 'None'
  " One :echomsg per line: a newline inside one message shows as ^@.
  let l:lines = split('[Cavim] ' . a:msg, "\n")
  if s:plain
    redraw
  endif
  let s:plain = l:hl ==# 'None' && len(l:lines) == 1
  execute 'echohl' l:hl
  for l:line in l:lines
    echomsg l:line
  endfor
  echohl None
endfunction

" For messages from timers and job callbacks: the user may be typing, and a
" message that wraps (or follows another one) raises "Press ENTER".  Keep the
" full text in :messages, show one screen line: a:2 when the text is longer.
function! cavim#ui#notify(msg, ...) abort
  let l:hl = a:0 ? a:1 : 'None'
  let l:text = '[Cavim] ' . a:msg
  " :silent keeps it out of :messages; tests read it here.
  let g:cavim_last_notify = a:msg
  silent echomsg l:text
  redraw
  execute 'echohl' l:hl
  echo s:fit(a:0 > 1 && !cavim#ui#fits(a:msg) ? '[Cavim] ' . a:2 : l:text)
  echohl None
endfunction

" One line that is gone with the next key; not in :messages.
function! cavim#ui#hint(msg) abort
  echo s:fit('[Cavim] ' . a:msg)
endfunction

" "Working ..." of a command that ends with a message of its own: not kept, and
" gone with the :redraw before that message (two of them wait for a key).
function! cavim#ui#progress(msg) abort
  redraw
  echo s:fit('[Cavim] ' . a:msg)
endfunction

" What a:Work returns.  a:msg is shown when that takes longer than a moment, and
" gone behind it.
function! cavim#ui#with_progress(msg, Work) abort
  let l:told = []
  let l:timer = timer_start(300, {-> [add(l:told, 1), cavim#ui#progress(a:msg)]})
  try
    return a:Work()
  finally
    call timer_stop(l:timer)
    if !empty(l:told)
      redraw
    endif
  endtry
endfunction

" A result that may be longer than the screen line: all of it in :messages.  a:2:
" what the line says then, what to do before why (else a:msg, cut).
function! cavim#ui#result(msg, ...) abort
  let l:hl = a:0 ? a:1 : 'None'
  call cavim#ui#echo(a:msg, l:hl)
  if !cavim#ui#fits(a:msg)
    let l:short = a:0 > 1 && !empty(a:2) ? a:2 : a:msg
    redraw
    execute 'echohl' l:hl
    echo s:fit('[Cavim] ' . l:short)
    echohl None
  endif
endfunction

function! cavim#ui#fits(msg) abort
  return strdisplaywidth('[Cavim] ' . a:msg) <= v:echospace
endfunction

" One column wide only where Vim itself uses UTF-8 (not with LANG=C).
function! s:more() abort
  return &encoding ==# 'utf-8' ? '…' : '~'
endfunction

" text, cut to what the last line takes without a "Press ENTER" (less than the
" width: 'ruler' and 'showcmd' are there too when a single window has no status
" line).  Before that, long paths become paths in the project; not those of a :!
" command, which is typed as it stands.
function! s:fit(text) abort
  if strdisplaywidth(a:text) <= v:echospace
    return a:text
  endif
  let l:command = matchstr(a:text, '\%(^\|\s\):!.*')
  let l:text = substitute(strpart(a:text, 0, len(a:text) - len(l:command)), '\%(^\|[[:space:](''"]\)\zs[~]\=/[^[:space:]()''",;:]*/[^[:space:]()''",;:]\+', '\=s:in_project(submatch(0))', 'g') . l:command
  return strdisplaywidth(l:text) <= v:echospace ? l:text
        \ : matchstr(l:text, '^.*\%<' . max([20, v:echospace]) . 'v') . s:more()
endfunction

" An absolute path relative to the current directory, or to the project it is in.
function! s:in_project(path) abort
  let l:path = fnamemodify(a:path, ':p')
  let l:here = fnamemodify(l:path, ':.')
  if l:here !=# l:path
    return l:here
  endif
  let l:root = cavim#lint#project_root(l:path) . '/'
  return stridx(l:path, l:root) == 0 ? l:path[len(l:root) :] : fnamemodify(l:path, ':~')
endfunction

" (A message of several lines is a list to read: it may wait for a key.)
function! cavim#ui#warn(msg, ...) abort
  call call(stridx(a:msg, "\n") < 0 ? 'cavim#ui#result' : 'cavim#ui#echo', [a:msg, 'WarningMsg'] + a:000)
endfunction

function! cavim#ui#error(msg, ...) abort
  call call(stridx(a:msg, "\n") < 0 ? 'cavim#ui#result' : 'cavim#ui#echo', [a:msg, 'ErrorMsg'] + a:000)
endfunction

" ---------------------------------------------------------------------------
" Highlight groups (defaults only; user/colorscheme settings win)
" ---------------------------------------------------------------------------

function! cavim#ui#define_highlights() abort
  highlight default link CavimRtlTreeTitle    Title
  highlight default link CavimRtlTreeModule   Type
  highlight default link CavimRtlTreeInstance Identifier
  highlight default link CavimRtlTreeFile     Comment
  highlight default link CavimRtlTreeGuide    NonText
  highlight default link CavimRtlTreeMarker   WarningMsg
  highlight default link CavimKeyGuide        Comment
  highlight default link CavimLintTitle       Title
  highlight default link CavimLintFile        Directory
  highlight default link CavimLintLine        LineNr
  highlight default link CavimLintError       ErrorMsg
  highlight default link CavimLintWarn        WarningMsg
  highlight default link CavimLintInfo        Special
  highlight default link CavimLintHint        Comment
  highlight default link CavimInterfaceTitle  Title
  highlight default link CavimInterfaceSub    Special
  highlight default link CavimInterfaceDim    Comment
  highlight default link CavimInterfaceWarn   WarningMsg
  highlight default link CavimInterfacePick   Visual
  highlight default link CavimPreviewTitle    Title
endfunction

" ---------------------------------------------------------------------------
" Match helpers.  matchaddpos() is window-local, but our highlights belong
" to a scratch buffer (tree, table, list, preview).  The ids are kept in
" w:cavim_matches together with the buffer they were made for
" (w:cavim_matches_buf), and the specs in b:cavim_hl.  When a
" window switches to another buffer, only these matches are removed (the
" user's own stay); when the scratch buffer comes back, they are re-added.
" ---------------------------------------------------------------------------

augroup cavim_ui_matches
  autocmd!
  autocmd BufWinEnter,BufEnter * call cavim#ui#follow_buffer()
augroup END

function! s:delete_ids(winid, var) abort
  for l:id in getwinvar(a:winid, a:var, [])
    call win_execute(a:winid, 'silent! call matchdelete(' . l:id . ')')
  endfor
  call setwinvar(a:winid, a:var, [])
endfunction

function! cavim#ui#clear_matches(winid) abort
  call s:delete_ids(a:winid, 'cavim_matches')
  let l:bnr = winbufnr(a:winid)
  if l:bnr > 0
    call setbufvar(l:bnr, 'cavim_hl', [])
  endif
endfunction

function! s:add(winid, group, pos, prio) abort
  let l:out = win_execute(a:winid,
        \ 'echo matchaddpos(' . string(a:group) . ', ' . string(a:pos) . ', ' . a:prio . ')')
  let l:id = str2nr(trim(l:out))
  if l:id > 0
    let l:ids = getwinvar(a:winid, 'cavim_matches', [])
    call add(l:ids, l:id)
    call setwinvar(a:winid, 'cavim_matches', l:ids)
    call setwinvar(a:winid, 'cavim_matches_buf', winbufnr(a:winid))
  endif
  return l:id
endfunction

" pos is a matchaddpos() position list, e.g. [lnum] or [lnum, col, len].
function! cavim#ui#match_pos(winid, group, pos, ...) abort
  let l:prio = a:0 ? a:1 : 10
  let l:id = s:add(a:winid, a:group, a:pos, l:prio)
  if l:id > 0
    let l:bnr = winbufnr(a:winid)
    call setbufvar(l:bnr, 'cavim_hl',
          \ getbufvar(l:bnr, 'cavim_hl', []) + [[a:group, a:pos, l:prio]])
  endif
  return l:id
endfunction

" BufWinEnter/BufEnter: the current window may show another buffer than the
" one its matches were made for.
function! cavim#ui#follow_buffer() abort
  let l:win = win_getid()
  let l:owner = getwinvar(l:win, 'cavim_matches_buf', -1)
  if l:owner == bufnr('%')
    return
  endif
  if l:owner > 0
    call s:delete_ids(l:win, 'cavim_matches')
    " RtlTree's current-node line (tree.vim) lives in the tree window too.
    call s:delete_ids(l:win, 'cavim_tree_sync')
    call setwinvar(l:win, 'cavim_matches_buf', -1)
  endif
  for [l:group, l:pos, l:prio] in get(b:, 'cavim_hl', [])
    call s:add(l:win, l:group, l:pos, l:prio)
  endfor
endfunction

function! cavim#ui#match_line(winid, lnum, group) abort
  " A whole-line match needs at least one column; [lnum] alone highlights the
  " entire line for matchaddpos().
  return cavim#ui#match_pos(a:winid, a:group, [a:lnum])
endfunction

" ---------------------------------------------------------------------------
" Scratch buffers
" ---------------------------------------------------------------------------

" Find a buffer by exact name; returns -1 when it does not exist.
function! cavim#ui#find_buffer(name) abort
  for l:info in getbufinfo()
    if bufname(l:info.bufnr) ==# a:name
      return l:info.bufnr
    endif
  endfor
  return -1
endfunction

" Find or create an unlisted nofile buffer called name.  Returns bufnr.
function! cavim#ui#scratch_buffer(name) abort
  let l:found = cavim#ui#find_buffer(a:name)
  if l:found >= 0
    return l:found
  endif
  let l:bnr = bufadd(a:name)
  call setbufvar(l:bnr, '&buftype', 'nofile')
  call setbufvar(l:bnr, '&bufhidden', 'hide')
  call setbufvar(l:bnr, '&swapfile', 0)
  call setbufvar(l:bnr, '&buflisted', 0)
  if !bufloaded(l:bnr)
    call bufload(l:bnr)
  endif
  return l:bnr
endfunction

" Replace the text of scratch buffer a:bnr and leave it read-only.  Clear
" 'readonly' first: changing a read-only buffer raises W10 (and a hit-enter
" prompt) on every re-render.
function! cavim#ui#set_lines(bnr, lines) abort
  call setbufvar(a:bnr, '&readonly', 0)
  call setbufvar(a:bnr, '&modifiable', 1)
  let l:lines = empty(a:lines) ? [''] : a:lines
  call setbufline(a:bnr, 1, l:lines)
  call deletebufline(a:bnr, len(l:lines) + 1, '$')
  call setbufvar(a:bnr, '&modified', 0)
  call setbufvar(a:bnr, '&modifiable', 0)
  call setbufvar(a:bnr, '&readonly', 1)
endfunction

" Show buffer bnr in a split in the current tabpage.  where: 'right' | 'bottom'
" | 'top' | 'left'.  Returns the window id (focus stays in the new window).
" Open file in the current window with cmd ('edit', 'split', 'vsplit',
" 'tabedit').  A file already shown there is not reloaded (":edit" on a
" modified buffer is E37), and when the buffer shown has unsaved changes
" and 'hidden' is off, the file opens in a split instead of failing.
function! cavim#ui#open_file(file, cmd) abort
  if a:cmd ==# 'edit' && bufnr('%') == bufnr('^' . fnameescape(fnamemodify(a:file, ':p')) . '$')
    return
  endif
  " As a name typed in :edit: the status line then has room for it.
  let l:file = fnameescape(fnamemodify(a:file, ':.'))
  try
    execute a:cmd l:file
  catch /^Vim\%((\a\+)\)\=:E37:/
    execute 'split' l:file
  endtry
endfunction

function! cavim#ui#show_in_split(bnr, where) abort
  if a:where ==# 'right'
    execute 'rightbelow vertical sbuffer' a:bnr
  elseif a:where ==# 'left'
    execute 'leftabove vertical sbuffer' a:bnr
  elseif a:where ==# 'top'
    execute 'leftabove sbuffer' a:bnr
  elseif a:where ==# 'botright'
    execute 'botright sbuffer' a:bnr
  else
    try
      execute 'rightbelow sbuffer' a:bnr
    catch /:E36:/
      " This window is too low to be split; the whole screen seldom is.
      try
        execute 'botright sbuffer' a:bnr
      catch /:E36:/
        execute 'tab sbuffer' a:bnr
      endtry
    endtry
  endif
  call s:scratch_window_options()
  return win_getid()
endfunction

function! s:scratch_window_options() abort
  setlocal nonumber norelativenumber nowrap nolist nospell
  setlocal winfixwidth
  setlocal signcolumn=no
  setlocal foldcolumn=0
  if exists('+winbar')
    setlocal winbar=
  endif
endfunction

" Get the window id showing buffer bnr, or -1.  Searches all tabpages.
function! cavim#ui#window_for_buffer(bnr) abort
  let l:wins = win_findbuf(a:bnr)
  return empty(l:wins) ? -1 : l:wins[0]
endfunction

" Close the window with id winid if it is valid.
function! cavim#ui#close_window(winid) abort
  if a:winid > 0 && win_id2tabwin(a:winid) != [0, 0]
    call win_gotoid(a:winid)
    try
      close!
    catch
    endtry
  endif
endfunction

" ---------------------------------------------------------------------------
" Preview window + confirm
" ---------------------------------------------------------------------------

let s:preview_win = -1

function! cavim#ui#preview(title, lines) abort
  let l:name = 'CavimPreview'
  let l:bnr = cavim#ui#scratch_buffer(l:name)
  call cavim#ui#define_highlights()
  let l:lines = copy(a:lines)
  call cavim#ui#set_lines(l:bnr, l:lines)
  let l:winid = cavim#ui#window_for_buffer(l:bnr)
  if l:winid < 0
    let l:winid = cavim#ui#show_in_split(l:bnr, 'bottom')
    call win_execute(l:winid, 'resize ' . max([3, min([len(l:lines) + 1, 20])]))
    " For :pclose and Ctrl-W z (one window of a tab page can have this).
    call win_execute(l:winid, 'silent! setlocal previewwindow')
  endif
  call win_execute(l:winid, 'normal! gg')
  call cavim#ui#clear_matches(l:winid)
  call cavim#ui#match_line(l:winid, 1, 'CavimPreviewTitle')
  " As in the other panes: without it q: is Vim's command-line window.
  call win_execute(l:winid, 'nnoremap <silent><buffer> q :close<CR>')
  let s:preview_win = l:winid
  call cavim#ui#echo(a:title, 'None')
  return l:winid
endfunction

function! cavim#ui#close_preview() abort
  " (:edit in that window makes it a source window.)
  if s:preview_win > 0 && win_id2tabwin(s:preview_win) != [0, 0]
        \ && bufname(winbufnr(s:preview_win)) ==# 'CavimPreview'
    call cavim#ui#close_window(s:preview_win)
  endif
  let s:preview_win = -1
endfunction

" The key guide for confirm() buttons: "[y] Apply    [n / Esc / q] Cancel".
function! cavim#ui#confirm_keys(buttons) abort
  let l:labels = map(split(a:buttons, "\n"), 'substitute(v:val, "&", "", "")')
  return printf('[y] %s    [n / Esc / q] %s', l:labels[0], join(l:labels[1:], ' / '))
endfunction

" Ask a yes/no question.  Returns 1 for the first button (Apply / Yes).
" Optional a:1 = buttons (confirm() syntax, first = accept), a:2 = default
" button for <CR>.  The answer is a key, never a GUI dialog (REVIEW item 26):
" y or the first button's accelerator accepts; n, q, <Esc>, <C-C> or another
" button's accelerator cancels.  An open preview window gets the key guide, and
" when it is longer than the window j/k, Ctrl-D/U, Ctrl-F/B, <PageDown>/<PageUp>,
" G/g and the mouse wheel scroll it.
" Fourth argument forces an explicit decision even with auto_confirm.
function! cavim#ui#confirm(title, ...) abort
  return s:ask(a:title, a:0 ? a:1 : "&Apply\n&Cancel", a:0 > 1 ? a:2 : 1, 0, a:0 > 2 && a:3) == 1
endfunction

" Like confirm() with more buttons, none of them Cancel: returns the button
" number (1-based) or 0 when cancelled.  y or <CR> on the default take that button, a button's
" accelerator takes it, n / q / <Esc> / <C-C> cancel.  Test hook: the same
" test_confirms queue (0 cancels, N picks button N).
function! cavim#ui#confirm_choice(title, buttons, ...) abort
  return s:ask(a:title, a:buttons, a:0 ? a:1 : 1, 1, 0)
endfunction

" Scroll the preview for key; it stops at the end of the text.
let s:scroll = {'j': "\<C-E>", "\<Down>": "\<C-E>", 'k': "\<C-Y>", "\<Up>": "\<C-Y>",
      \ "\<C-D>": "\<C-D>", "\<C-U>": "\<C-U>", "\<C-F>": "\<C-F>", "\<C-B>": "\<C-B>",
      \ "\<PageDown>": "\<C-F>", "\<PageUp>": "\<C-B>", 'G': 'G', 'g': 'gg', "\<End>": 'G', "\<Home>": 'gg',
      \ "\<ScrollWheelDown>": "3\<C-E>", "\<ScrollWheelUp>": "3\<C-Y>"}

function! s:scroll_preview(key) abort
  call win_execute(s:preview_win, 'normal! ' . s:scroll[a:key])
  if line('w0', s:preview_win) + winheight(s:preview_win) - 1 > line('$', s:preview_win)
    call win_execute(s:preview_win, 'normal! Gzb')
  endif
endfunction

" Whether an open preview is longer than its window.
function! s:preview_long() abort
  return s:preview_win > 0 && win_id2tabwin(s:preview_win) != [0, 0]
        \ && line('$', s:preview_win) > winheight(s:preview_win)
endfunction

function! s:ask(title, buttons, default, multi, explicit) abort
  let l:buttons = a:buttons
  let l:default = a:default
  if a:multi
    " Every button is a choice; cancelling is n / Esc / q.
    let l:guide = '[y] ' . join(map(split(l:buttons, "\n"), {i, v -> (i ? '[' . tolower(matchstr(v, '&\zs.')) . '] ' : '')
          \ . substitute(v, '&', '', '')}), '    ') . '    [n / Esc / q] Cancel'
  else
    let l:guide = cavim#ui#confirm_keys(l:buttons)
  endif
  if s:preview_win > 0 && win_id2tabwin(s:preview_win) != [0, 0]
    let l:pb = winbufnr(s:preview_win)
    " The key guide of this question (an earlier question's is replaced).
    let l:body = getbufline(l:pb, 1, '$')
    if l:body[-1] =~# '\V[y]' && len(l:body) > 1
      let l:body = l:body[: -3]
    endif
    call cavim#ui#set_lines(l:pb, l:body + ['', '  ' . l:guide])
    call win_execute(s:preview_win, 'resize ' . max([3, min([line('$', s:preview_win) + 1, 20])]))
    call cavim#ui#match_line(s:preview_win, line('$', s:preview_win), 'CavimKeyGuide')
  endif
  " Test hook: g:cavim.test_confirms is a queue of 0/1 answers
  " (checked before auto_confirm so a test can exercise Cancel).
  if has_key(get(g:, 'cavim', {}), 'test_confirms')
    let l:queue = g:cavim.test_confirms
    let g:cavim_last_confirm = a:title
    let g:cavim_last_confirm_preview = s:preview_win > 0
          \ && win_id2tabwin(s:preview_win) != [0, 0] ? getbufline(winbufnr(s:preview_win), 1, '$') : []
    return empty(l:queue) ? 0 : remove(l:queue, 0)
  endif
  if !a:explicit && get(get(g:, 'cavim', {}), 'auto_confirm', 0)
    return 1
  endif
  let l:acc = map(split(l:buttons, "\n"), 'tolower(matchstr(v:val, "&\\zs."))')
  let l:yes = ['y', l:acc[0]]
  let l:no = ['n', 'q', "\<Esc>", "\<C-C>"] + (a:multi ? [] : l:acc[1:])
  let l:lines = split(a:title, "\n", 1)
  let l:long = s:preview_long()
  let l:draw = 1
  while 1
    " A key that means nothing here does not print a long question again.
    if l:draw
      redraw
      let l:below = l:long ? line('$', s:preview_win) - line('w$', s:preview_win) : 0
      " Behind a list of files the keys would read as part of its last row.
      for l:l in len(l:lines) > 1 ? l:lines : []
        echo l:l
      endfor
      echohl Question
      echon (len(l:lines) > 1 ? "\n" : l:lines[0] . '  ') . l:guide . ' '
            \ . (l:long ? '  (' . (l:below > 0 ? '+' . l:below . ' lines, ' : '') . 'j/k scroll) ' : '')
      echohl None
    endif
    let l:k = getcharstr()
    if l:k ==# "\r"
      let l:ans = a:multi ? l:default : l:default == 1
      break
    elseif index(l:yes, tolower(l:k)) >= 0
      let l:ans = 1
      break
    elseif a:multi && index(l:acc, tolower(l:k)) > 0
      let l:ans = index(l:acc, tolower(l:k)) + 1
      break
    elseif index(l:no, l:k) >= 0 || index(l:no, tolower(l:k)) >= 0
      let l:ans = 0
      break
    elseif l:long && has_key(s:scroll, l:k)
      call s:scroll_preview(l:k)
      let l:draw = 1
      continue
    endif
    let l:draw = 0
  endwhile
  redraw
  echo ''
  return l:ans
endfunction

" ---------------------------------------------------------------------------
" Pickers
" ---------------------------------------------------------------------------

let g:cavim_ui_candidates = []

function! cavim#ui#complete_candidates(arglead, cmdline, cursorpos) abort
  let l:out = []
  for l:item in get(g:, 'cavim_ui_candidates', [])
    if stridx(l:item, a:arglead) == 0
      call add(l:out, l:item)
    endif
  endfor
  return sort(l:out)
endfunction

" Line-input with optional completion candidates.  Empty string = cancelled.
function! cavim#ui#input(prompt, ...) abort
  " Test hook: when g:cavim.test_inputs is a list, consume answers
  " from it instead of prompting (used by the headless integration tests).
  if has_key(get(g:, 'cavim', {}), 'test_inputs')
    let g:cavim_last_input = {'prompt': a:prompt, 'default': a:0 ? a:1 : ''}
    let l:queue = get(g:cavim, 'test_inputs', [])
    if empty(l:queue)
      return ''
    endif
    return remove(l:queue, 0)
  endif
  let l:default = a:0 ? a:1 : ''
  let l:candidates = a:0 > 1 ? a:2 : []
  if !empty(l:candidates)
    let g:cavim_ui_candidates = l:candidates
    return input(a:prompt, l:default, 'customlist,cavim#ui#complete_candidates')
  endif
  return input(a:prompt, l:default)
endfunction

" Pick one item from a list in a popup menu (REVIEW items 25, 35).  Returns
" the index (0-based) or -1 when cancelled.  fmt is an optional printf format;
" the item is passed as the only argument.  Without fmt, items must be strings.
" Keys: j/k, <Up>/<Down>, <C-N>/<C-P> move; typing filters (case-insensitive
" substring), <BS> edits the filter; a number with an empty filter picks that
" item, at once when no longer number is possible (12 of 15), else with <CR>;
" <CR> picks the current one; <Esc>/<C-C> cancels.
" Optional a:2: the item the cursor starts on (0-based), e.g. the earlier
" choice when a step is shown again.
" Test hook: g:cavim.test_selects is a queue of answers: an index,
" or a string naming the string item that equals it or starts with it and a
" space (an unknown name is an error, so a test cannot pick by accident).
function! cavim#ui#select(items, prompt, ...) abort
  if empty(a:items)
    return -1
  endif
  if has_key(get(g:, 'cavim', {}), 'test_selects')
    let g:cavim_last_select = copy(a:items)
    let g:cavim_last_select_prompt = a:prompt
    let g:cavim_last_select_cursor = a:0 > 1 ? a:2 : 0
    let l:queue = get(g:cavim, 'test_selects', [])
    if empty(l:queue)
      return -1
    endif
    let l:ans = remove(l:queue, 0)
    if type(l:ans) != v:t_string
      return l:ans
    endif
    for l:i in range(len(a:items))
      if type(a:items[l:i]) == v:t_string
            \ && (a:items[l:i] ==# l:ans || stridx(a:items[l:i], l:ans . ' ') == 0)
        return l:i
      endif
    endfor
    throw 'test_selects: no item ' . string(l:ans) . ' in ' . string(a:items)
  endif
  let l:fmt = a:0 ? a:1 : '%s'
  return s:menu(cavim#ui#menu_labels(a:items, l:fmt), a:prompt, 0, a:0 > 1 ? a:2 : 0).index
endfunction

" Pick a name from candidates in the popup menu, or type a new one: <CR> with
" no match, or <C-E> at any time, takes the typed text.  Returns '' when
" cancelled.  Test hook: g:cavim.test_inputs, as for input().
function! cavim#ui#pick(prompt, candidates) abort
  if has_key(get(g:, 'cavim', {}), 'test_inputs') || empty(a:candidates)
    return cavim#ui#input(a:prompt . ' ', '', a:candidates)
  endif
  let l:r = s:menu(cavim#ui#menu_labels(a:candidates, '%s'), a:prompt, 1, 0)
  return l:r.index >= 0 ? a:candidates[l:r.index] : l:r.text
endfunction

" The numbered rows; the numbers as wide as the last one.
function! cavim#ui#menu_labels(items, fmt) abort
  let l:digits = len(len(a:items))
  return map(copy(a:items), {i, v -> printf('%*d. ', l:digits, i + 1)
        \ . (type(v) == v:t_string && a:fmt ==# '%s' ? v : printf(a:fmt, v))})
endfunction

" Labels shown by the menu for a filter: [[index, label], ...].  names is what
" s:filter_names(labels) gives, for who asks again and again.
function! cavim#ui#menu_filter(labels, filter, ...) abort
  let l:shown = map(copy(a:labels), '[v:key, v:val]')
  if a:filter ==# ''
    return l:shown
  endif
  let l:names = a:0 ? a:1 : s:filter_names(a:labels)
  let l:filter = tolower(a:filter)
  return filter(l:shown, 'stridx(l:names[v:key], l:filter) >= 0')
endfunction

" What the filter looks at: a label without its number, in lower case.
function! s:filter_names(labels) abort
  return map(copy(a:labels), 'tolower(substitute(v:val, "^ *\\d\\+\\. ", "", ""))')
endfunction

let s:menu_win = 0
" Lines, or percent of a page.
let s:menu_steps = {"\<ScrollWheelDown>": 3, "\<ScrollWheelUp>": -3, "\<PageDown>": 100, "\<PageUp>": -100,
      \ "\<C-F>": 100, "\<C-B>": -100, "\<C-D>": 50, "\<C-U>": -50}
let s:menu_clicks = {"\<LeftMouse>": 'click', "\<2-LeftMouse>": 'again', "\<3-LeftMouse>": 'again', "\<4-LeftMouse>": 'again',
      \ "\<LeftDrag>": 'drag', "\<2-LeftDrag>": 'drag', "\<3-LeftDrag>": 'drag', "\<4-LeftDrag>": 'drag'}

" Popup id of the open menu (0: none), for tests.
function! cavim#ui#menu_popup() abort
  return s:menu_win
endfunction

" Returns {'index': i or -1, 'text': typed text when allow_new took it}.
function! s:menu(labels, prompt, allow_new, cur) abort
  let l:filter = ''
  let l:cur = a:cur
  let l:num = ''
  let l:for = v:null
  let l:names = []
  let l:clicked = -1
  let l:width = max(map(copy(a:labels), 'strdisplaywidth(v:val)') + [strdisplaywidth(a:prompt) + 2, 24])
  let s:menu_win = popup_create([], {'title': ' ' . a:prompt . ' ', 'border': [], 'padding': [0, 1, 0, 1],
        \ 'highlight': 'Pmenu', 'borderhighlight': ['PmenuSbar'], 'minwidth': l:width,
        \ 'maxheight': max([3, &lines - 6]), 'cursorline': 1, 'zindex': 250,
        \ 'mapping': 0, 'wrap': 0, 'scrollbar': len(a:labels) > max([3, &lines - 6])})
  try
    while 1
      " (thousands of instances: not again for a key that only moves)
      if l:for isnot# l:filter
        let l:for = l:filter
        let l:clicked = -1
        if l:filter !=# '' && empty(l:names)
          let l:names = s:filter_names(a:labels)
        endif
        let l:shown = cavim#ui#menu_filter(a:labels, l:filter, l:names)
        call popup_settext(s:menu_win, empty(l:shown) ? ['  (no match)'] : map(copy(l:shown), 'v:val[1]'))
      endif
      let l:cur = empty(l:shown) ? 0 : min([max([l:cur, 0]), len(l:shown) - 1])
      call win_execute(s:menu_win, 'call cursor(' . (l:cur + 1) . ', 1)')
      redraw
      let l:at = popup_getpos(s:menu_win)
      let l:more = len(l:shown) > l:at.core_height
      let l:hint = (l:num ==# '' ? '' : 'number: ' . l:num . '    ')
            \ . (l:filter ==# '' ? '' : (a:allow_new ? 'name: ' : 'filter: ') . l:filter . '    ')
            \ . (l:more ? printf('%d-%d of %d  ', l:at.firstline, l:at.lastline, len(l:shown)) : '')
            \ . (a:allow_new && l:filter !=# '' ? '[Ctrl-E] use the typed name  ' : '')
            \ . '[number/Enter] select  type to filter  ' . (l:more ? '[j/k PgDn]' : '[j/k]') . ' move  [Esc] cancel'
            \ . (a:allow_new && l:filter ==# '' ? '  [Ctrl-E] use the typed name' : '')
      let l:mouse = &mouse ==# '' ? '' : '  [double click] select'
      echo s:fit(l:hint . (strdisplaywidth(l:hint . l:mouse) <= v:echospace ? l:mouse : ''))
      let l:k = getcharstr()
      let l:typed = l:num
      let l:num = ''
      if l:k ==# "\<Esc>" || l:k ==# "\<C-C>"
        return {'index': -1, 'text': ''}
      elseif l:k ==# "\r" && empty(l:shown)
        return {'index': -1, 'text': a:allow_new ? l:filter : ''}
      elseif l:k ==# "\r"
        return {'index': l:shown[l:cur][0], 'text': ''}
      elseif l:k ==# "\<C-E>" && a:allow_new && l:filter !=# ''
        return {'index': -1, 'text': l:filter}
      elseif index(["\<Down>", "\<C-N>", "\<Tab>"], l:k) >= 0 || (l:k ==# 'j' && l:filter ==# '')
        let l:cur = empty(l:shown) ? 0 : (l:cur + 1) % len(l:shown)
      elseif index(["\<Up>", "\<C-P>", "\<S-Tab>"], l:k) >= 0 || (l:k ==# 'k' && l:filter ==# '')
        let l:cur = empty(l:shown) ? 0 : (l:cur - 1 + len(l:shown)) % len(l:shown)
      elseif has_key(s:menu_steps, l:k)
        " (part of a page, or lines; it stops at the ends)
        let l:cur += s:menu_steps[l:k] > 9 || s:menu_steps[l:k] < -9
              \ ? max([1, l:at.core_height * abs(s:menu_steps[l:k]) / 100]) * (s:menu_steps[l:k] < 0 ? -1 : 1) : s:menu_steps[l:k]
      elseif has_key(s:menu_clicks, l:k)
        let l:mouse = getmousepos()
        let l:row = l:mouse.winid == s:menu_win ? l:mouse.line - 1 : -1
        if l:at.scrollbar && l:mouse.winid == s:menu_win && l:mouse.screencol >= l:at.col + l:at.width - 2
          let l:cur = (len(l:shown) - 1) * (l:mouse.screenrow - l:at.core_line) / max([1, l:at.core_height - 1])
        elseif s:menu_clicks[l:k] ==# 'drag'
          " (a hand that moves while it clicks)
        elseif l:mouse.winid != s:menu_win
          " (the second click of the double click that opened this menu is not one)
          if s:menu_clicks[l:k] ==# 'click'
            return {'index': -1, 'text': ''}
          endif
        elseif l:row >= 0 && l:row < len(l:shown) && l:mouse.screenrow >= l:at.core_line
              \ && l:mouse.screenrow < l:at.core_line + l:at.core_height
          " A second click on a row takes it, however slow.
          if l:row == l:clicked && l:row == l:cur
            return {'index': l:shown[l:row][0], 'text': ''}
          elseif s:menu_clicks[l:k] ==# 'click'
            let l:clicked = l:row
            let l:cur = l:row
          endif
        endif
      elseif (l:k ==# "\<BS>" || l:k ==# "\<C-H>") && l:typed !=# ''
        let l:num = l:typed[: -2]
        let l:cur = max([0, str2nr(l:num) - 1])
      elseif l:k ==# "\<BS>" || l:k ==# "\<C-H>"
        let l:filter = l:filter[: -2]
        let l:cur = 0
      elseif l:k =~# '^\d$' && l:filter ==# ''
        let l:n = str2nr(l:typed . l:k)
        if l:n < 1 || l:n > len(a:labels)
          let l:num = l:typed
        elseif l:n * 10 > len(a:labels)
          return {'index': l:n - 1, 'text': ''}
        else
          let l:num = l:typed . l:k
          let l:cur = l:n - 1
        endif
      elseif l:k ==# '/' && l:filter ==# '' && !a:allow_new
        " (the habit of searching: typing filters without it)
      elseif l:k =~# '^[[:print:]]$'
        let l:filter .= l:k
        let l:cur = 0
      endif
    endwhile
  finally
    call popup_close(s:menu_win)
    let s:menu_win = 0
    redraw
    echo ''
  endtry
endfunction

" ---------------------------------------------------------------------------
" Misc
" ---------------------------------------------------------------------------

function! cavim#ui#trim(s) abort
  return substitute(a:s, '^\s*\(.\{-}\)\s*$', '\1', '')
endfunction

function! cavim#ui#display_width(s) abort
  return strdisplaywidth(a:s)
endfunction

" Pad s on the right with spaces to display width w (like printf %-Ns, but
" display-width aware).
function! cavim#ui#pad_right(s, w) abort
  let l:d = a:w - strdisplaywidth(a:s)
  return a:s . (l:d > 0 ? repeat(' ', l:d) : '')
endfunction
