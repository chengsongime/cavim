" The keys of Verilog buffers, and RTL navigation (E3, review RTL-A):
" yegappan/lsp's peek definition, peek references, outline and syntax
" selection, on our keys, without losing the place in a long module.
"
"   <Leader>pd  peek at the definition    (popup; focus and cursor stay)
"   <Leader>pr  peek at the references    (popup menu; focus and cursor stay)
"   <Leader>o   outline: open and go in, or close.  In the outline, q closes
"               it and returns to the window, cursor and view it was entered
"               from; <CR> jumps (and stays jumped), p previews.
"   <Leader>+   select the syntax node at the cursor, then the next larger
"   <Leader>-   (visual) the next smaller one, back to where it started
"
" A key the user already maps in that mode (globally or in the buffer) is
" left as it is.
if exists('g:autoloaded_cavim_nav')
  finish
endif
let g:autoloaded_cavim_nav = 1

" [mode, lhs, rhs] of all keys (docs/MANUAL.md lists them).
let s:keys = [
      \ ['n', 'gd', ':LspGotoDefinition<CR>'],
      \ ['n', 'gr', ':LspShowReferences<CR>'],
      \ ['n', 'K', ":call cavim#lsp#browse('cavim#width#show', '', 1)<CR>"],
      \ ['n', '<Leader>rn', ':LspRename<CR>'],
      \ ['n', '<Leader>ca', ':CvAction<CR>'],
      \ ['x', '<Leader>ca', ':CvAction<CR>'],
      \ ['n', '<Leader>vd', ':Verdi<CR>'],
      \ ['n', '<Leader>f', ':CvFormat<CR>'],
      \ ['x', '<Leader>f', ':CvFormat<CR>'],
      \ ['n', '<Leader>rt', ':CvTree<CR>'],
      \ ['n', '<Leader>rw', ':CvAutoWire<CR>'],
      \ ['n', ']d', ":<C-U>execute v:count1 . 'LspDiagNextWrap'<CR>"],
      \ ['n', '[d', ":<C-U>execute v:count1 . 'LspDiagPrevWrap'<CR>"],
      \ ['n', '<Leader>d', ':LspDiagShow<CR>'],
      \ ['n', '<Leader>pd', '<Cmd>LspPeekDefinition<CR>'],
      \ ['n', '<Leader>pr', '<Cmd>LspPeekReferences<CR>'],
      \ ['n', '<Leader>o', '<Cmd>call cavim#nav#outline()<CR>'],
      \ ['n', '<Leader>+', '<Cmd>LspSelectionExpand<CR>'],
      \ ['x', '<Leader>+', '<Cmd>LspSelectionExpand<CR>'],
      \ ['x', '<Leader>-', '<Cmd>LspSelectionShrink<CR>'],
      \ ]

" Buffer keys, for cavim#attach_buffer().  Returns the [mode, lhs] left
" to a mapping of the user's.
" 'tagfunc': the server's definition, then a tags file.  Without one [] says "not
" found" in one line; v:null would add that there is no tags file, and wait for a key.
function! cavim#nav#tag(pat, flags, info) abort
  let l:tags = exists('*LspAddServer') ? lsp#lsp#TagFunc(a:pat, a:flags, a:info) : v:null
  return l:tags is v:null && empty(tagfiles()) ? [] : l:tags
endfunction

function! cavim#nav#maps() abort
  call s:autocmds()
  let l:kept = []
  for [l:mode, l:lhs, l:rhs] in s:keys
    let l:have = maparg(l:lhs, l:mode, 0, 1)
    if !empty(l:have) && get(l:have, 'rhs', '') !=# l:rhs
      call add(l:kept, [l:mode, l:lhs])
      continue
    endif
    execute l:mode . 'noremap <buffer> <silent>' l:lhs l:rhs
  endfor
  let b:cavim_nav_kept = l:kept
  return l:kept
endfunction

function! s:autocmds() abort
  augroup cavim_nav
    autocmd!
    " Entering the outline remembers where from; its q goes back there.  The
    " outline's p visits the source and comes back at once: not a new entry.
    " Settling outside the outline (a <CR> jump) forgets the place.
    autocmd WinEnter * if bufname('%') ==# 'LSP-Outline' && empty(s:from) | call s:entered() | endif
    autocmd SafeState * if !empty(s:from) && bufname('%') !=# 'LSP-Outline' | let s:from = {} | endif
    autocmd User LspOutlineSetup call s:outline_setup()
  augroup END
endfunction

" However the outline was opened (the client's menu, :LspOutline, our key).
function! s:outline_setup() abort
  nnoremap <buffer> <silent> q <Cmd>call cavim#nav#outline_quit()<CR>
  nmap <buffer> <silent> <2-LeftMouse> <CR>
  " The names need the columns; the folds have zc and zo.
  setlocal signcolumn=no foldcolumn=0 conceallevel=2 concealcursor=nc
endfunction

" After a change from outside: the names and lines of the outline are the old ones.
function! cavim#nav#outline_refresh() abort
  if bufwinid('LSP-Outline') != -1 && exists('*g:LspRequestDocSymbols')
    call g:LspRequestDocSymbols()
  endif
endfunction

let s:from = {}

function! s:entered() abort
  let l:prev = win_getid(winnr('#'))
  if l:prev <= 0 || bufname(winbufnr(l:prev)) ==# 'LSP-Outline'
    return
  endif
  let s:view = {}
  call win_execute(l:prev, 'let s:view = winsaveview()')
  let s:from = {'win': l:prev, 'buf': winbufnr(l:prev), 'view': s:view}
endfunction

" What the outline calls the kinds of symbols, in this order.
function! cavim#nav#outline_kinds() abort
  return [['Module', 'Modules'], ['Interface', 'Interfaces'], ['Package', 'Packages'], ['Class', 'Classes'],
        \ ['Constant', 'Parameters'], ['Property', 'Ports'], ['Object', 'Instances'], ['Namespace', 'Blocks'],
        \ ['TypeParameter', 'Types'], ['Enum', 'Enums'], ['Struct', 'Structs'], ['Variable', 'Signals'],
        \ ['Function', 'Functions'], ['Method', 'Tasks'], ['Field', 'Fields'], ['EnumMember', 'Values']]
endfunction

" <Leader>o: open the outline and go into it, or close it.
function! cavim#nav#outline() abort
  let l:wid = bufwinid('LSP-Outline')
  if l:wid != -1
    if win_getid() == l:wid
      call cavim#nav#outline_quit()
    else
      call win_execute(l:wid, 'quit')
    endif
    return
  endif
  let s:from = {}
  LspOutline open
  let l:wid = bufwinid('LSP-Outline')
  if l:wid != -1
    call win_gotoid(l:wid)
  elseif !cavim#lsp#is_attached()
    call cavim#ui#warn('CvOutline: this window shows no SystemVerilog file')
  endif
endfunction

" q in the outline: close it, back to the window, cursor and view it was
" entered from (if that window still shows the same buffer).
function! cavim#nav#outline_quit() abort
  let l:from = s:from
  let s:from = {}
  let l:wid = bufwinid('LSP-Outline')
  if l:wid != -1
    call win_execute(l:wid, 'quit')
  endif
  if !empty(l:from) && win_gotoid(l:from.win) && bufnr('%') == l:from.buf
    call winrestview(l:from.view)
  endif
endfunction

" Where q in the outline would return: {win, buf, view} or {} (for tests).
function! cavim#nav#outline_from() abort
  return copy(s:from)
endfunction
