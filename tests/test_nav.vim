" RTL navigation on connect_flow's core.sv: peek at a
" definition and at references without leaving the window or moving the
" cursor; the outline returns to the window, cursor and view it was entered
" from (q) unless a symbol was jumped to (<CR>); the syntax selection grows a
" level at a time and shrinks back; a key the user already maps is kept.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore

" The user's own <Leader>o, made before any SV buffer is opened.
nnoremap <Leader>o <Cmd>let g:my_outline = 1<CR>

let s:dir = TCopyFixture('connect_flow')
execute 'edit' s:dir . '/core.sv'
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  if !empty(cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri(), 'lazy']).result)
    break
  endif
  sleep 100m
endfor
sleep 500m

" ---- keys ---------------------------------------------------------------------------
for [s:mode, s:lhs, s:cmd] in [['n', '<Leader>pd', 'LspPeekDefinition'], ['n', '<Leader>pr', 'LspPeekReferences'],
      \ ['n', '<Leader>+', 'LspSelectionExpand'], ['x', '<Leader>+', 'LspSelectionExpand'],
      \ ['x', '<Leader>-', 'LspSelectionShrink']]
  let s:m = maparg(s:lhs, s:mode, 0, 1)
  call TEqual([get(s:m, 'buffer', 0), get(s:m, 'rhs', '')], [1, '<Cmd>' . s:cmd . '<CR>'], s:mode . ' ' . s:lhs . ': buffer key')
endfor
call TEqual(maparg('<Leader>o', 'n'), '<Cmd>let g:my_outline = 1<CR>', "the user's <Leader>o kept")
call TEqual(b:cavim_nav_kept, [['n', '<Leader>o']], 'and reported as kept')
call TTrue(exists(':CvOutline') == 2, ':CvOutline for the outline instead')

" ---- peek at the definition: a popup; window and cursor stay ------------------------
call cursor(8, 6)
let s:win = win_getid()
let s:pos = getcurpos()
call feedkeys("\\pd", 'x')
call TEqual(map(popup_list(), 'fnamemodify(bufname(winbufnr(v:val)), ":t")'), ['fifo.sv'], 'peek: fifo.sv in a popup')
call TEqual([win_getid(), getcurpos()], [s:win, s:pos], 'peek: same window and cursor')
call popup_clear()
call TEqual([win_getid(), getcurpos()], [s:win, s:pos], 'peek closed: same window and cursor')

" ---- peek at the references ----------------------------------------------------------
call cursor(11, 21)
let s:pos = getcurpos()
" (The popup menu does not outlive feedkeys(..., 'x'); the key's command is
" checked above.)
" The server's reference index can lag behind connectInfo: ask again (as a
" user would) until it answers, for up to 5 s.
let s:want = ['6:     logic w_full;', '11:         .o_full  (w_full),',
      \ '14:     assign o_busy = w_full & ~w_empty;']
for s:i in range(25)
  silent LspPeekReferences
  let s:lists = map(popup_list(), 'getbufline(winbufnr(v:val), 1, "$")')
  if index(s:lists, s:want) >= 0
    break
  endif
  call popup_clear()
  call cursor(s:pos[1], s:pos[2])
  sleep 200m
endfor
call TTrue(index(s:lists, s:want) >= 0, 'references: the three uses of w_full (popups: ' . string(s:lists) . ', messages: ' . execute('messages')[-300:] . ')')
call TEqual([win_getid(), getcurpos()], [s:win, s:pos], 'references: same window and cursor')
call popup_clear()

" ---- syntax selection ----------------------------------------------------------------
" From w_full in `.o_full  (w_full),`: the name, the connection, the list.
function! s:select(keys) abort
  call cursor(11, 21)
  call feedkeys(a:keys . "\<Esc>", 'x')
  return [getpos("'<")[1:2], getpos("'>")[1:2]]
endfunction
call TEqual(s:select("\\+"), [[11, 19], [11, 24]], 'selection: w_full')
call TEqual(s:select("\\+\\+"), [[11, 9], [11, 25]], 'expand: .o_full  (w_full)')
call TEqual(s:select("\\+\\+\\+"), [[9, 9], [12, 26]], 'expand: the port connections')
call TEqual(s:select("\\+\\+\\+\\-"), [[11, 9], [11, 25]], 'shrink: back one level')
call TEqual(s:select("\\+\\+\\+\\-\\-"), [[11, 19], [11, 24]], 'shrink: back to w_full')
call TEqual(win_getid(), s:win, 'selection: same window')

" ---- outline: q returns to where it was entered from ------------------------------------
function! s:wait_outline() abort
  for l:i in range(50)
    let l:w = bufwinid('LSP-Outline')
    if l:w != -1 && len(getbufline(winbufnr(l:w), 1, '$')) > 3
      return 1
    endif
    sleep 100m
  endfor
  return 0
endfunction
call cursor(14, 5)
normal! zt
let s:view = winsaveview()
CvOutline
call TTrue(s:wait_outline(), 'outline: symbols listed')
call TEqual(bufname('%'), 'LSP-Outline', 'outline: focus in the outline')
" The kinds have RTL names, stand below each other and are all visible.
let s:kinds = filter(getline(1, '$'), 'v:val =~# "^    [A-Z][a-z]\\+$"')
call TEqual(map(copy(s:kinds), 'trim(v:val)'), ['Ports', 'Instances', 'Signals'], 'outline: kinds, in order')
call TEqual(filter(range(1, line('$')), 'foldclosed(v:val) > 0'), [], 'outline: nothing folded')
call TEqual([winwidth(0), &l:signcolumn, &l:foldcolumn], [32, 'no', 0], 'outline: room for the names')
" p previews a symbol in the source window; q comes back to the place before.
call search('^\s*w_empty$')
call feedkeys('p', 'x')
call TEqual(bufname('%'), 'LSP-Outline', 'p: still in the outline')
call TEqual(line('.', s:win), 7, 'p: the source shows w_empty')
call feedkeys('q', 'x')
call TEqual(bufwinid('LSP-Outline'), -1, 'q: outline closed')
call TEqual(win_getid(), s:win, 'q: back in the source window')
call TEqual(winsaveview(), s:view, 'q: cursor and view as before')

" <CR> jumps: the jump stays, and <Leader>o from the source closes the outline.
CvOutline
call TTrue(s:wait_outline(), 'again: symbols listed')
call search('^\s*u_fifo$')
call feedkeys("\<CR>", 'x')
call TEqual(win_getid(), s:win, '<CR>: in the source window')
call TEqual(line('.'), 8, '<CR>: on u_fifo')
CvOutline
call TEqual(bufwinid('LSP-Outline'), -1, 'CvOutline from the source: closed')
call TEqual([win_getid(), line('.')], [s:win, 8], 'closing it does not move the source')

" ---- the user's key still does what the user said --------------------------------------
call feedkeys("\\o", 'x')
call TEqual(get(g:, 'my_outline', 0), 1, "the user's <Leader>o ran")
call TEqual(bufwinid('LSP-Outline'), -1, 'and no outline was opened')

call TDone('test_nav')
