" The pickers take the mouse and the page keys: a click selects a row, a double
" click (or a second click on that row) takes it, one outside cancels, the wheel
" and <PageDown> move; the line below tells which rows of how many are seen.
" Driven with real key and mouse codes.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
call TInTerminal(expand('<sfile>:p'), 30, 100)
let g:cavim = {}
set ttimeout ttimeoutlen=10 notimeout mouse=a ttymouse=sgr
let s:items = map(range(1, 60), {_, n -> 'item_' . n})

" What the terminal sends for a button at row and column of the screen.
function! s:mouse(button, row, col) abort
  return "\<Esc>[<" . a:button . ';' . a:col . ';' . a:row . 'M'
endfunction
function! s:click(row, col) abort
  return s:mouse(0, a:row, a:col) . "\<Esc>[<0;" . a:col . ';' . a:row . 'm'
endfunction

" Where the menu of s:items is, and its hint line.
let g:seen = {}
function! s:look(...) abort
  let l:win = cavim#ui#menu_popup()
  if l:win
    let g:seen = popup_getpos(l:win)
    let g:seen.hint = join(map(range(1, &columns), 'screenstring(&lines, v:val)'), '')
    call timer_stop(g:look)
    call feedkeys("\<Esc>", 't')
  endif
endfunction
function! s:open(keys) abort
  let g:look = timer_start(20, function('s:look'), {'repeat': -1})
  call feedkeys(a:keys, 't')
  call cavim#ui#select(s:items, 'Which one?')
  call timer_stop(g:look)
  return g:seen
endfunction
function! s:select(keys) abort
  " ('t' and the end mark: nothing of a menu that closed early is left)
  call feedkeys(a:keys, 't')
  let l:i = cavim#ui#select(s:items, 'Which one?')
  while getchar(0) isnot# 0
  endwhile
  return l:i
endfunction

let s:at = s:open('')
let s:h = s:at.core_height
let s:row = s:at.core_line
let s:col = s:at.core_col + 8
call TTrue(s:h > 10 && s:h < 60, 'the menu is shorter than the list: ' . s:h)
call TMatch(s:at.hint, '^1-' . s:h . ' of 60  \[number/Enter\] select', 'the hint: rows seen, and that a number takes an entry')
call TMatch(s:open("\<End>\<PageDown>\<PageDown>\<PageDown>\<PageDown>").hint, '^' . (61 - s:h) . '-60 of 60 ', 'the hint at the end')
call TMatch(s:open('item_7').hint, '^filter: item_7    \[number', 'no rows of how many when all are seen')

" The mouse is named where the line has room for it.
set laststatus=2
let [s:all, s:items] = [s:items, ['one', 'two']]
call TMatch(s:open('').hint, '\[Esc\] cancel  \[double click\] select\s*$', 'the hint names the double click')
call TMatch(s:open('t').hint, '^filter: t    \[number/Enter\] select .* \[Esc\] cancel\s*$', 'no room for it: the rest is whole')
let s:items = s:all
set laststatus=1

call TEqual(s:select(s:click(s:row + 4, s:col) . "\r"), 4, 'a click selects a row, <CR> takes it')
call TEqual(s:select(s:click(s:row + 8, s:col) . s:click(s:row + 8, s:col)), 8, 'a double click takes it')
call TEqual(s:select(s:click(s:row + 8, s:col) . "j\r"), 1, 'the second click of a double click does nothing in a menu it opened')
call TEqual(s:select(s:click(s:row + 4, s:col) . s:click(s:row + 6, s:col) . "\r"), 6, 'a click on another row selects that one')
call TEqual(s:select(s:click(s:row + 4, s:col) . 'jk' . s:click(s:row + 4, s:col)), 4, 'a click on the row it selected takes it')
call TEqual(s:select(s:click(s:row, s:col) . "\r"), 0, 'one click on the first row does not take it')
call TEqual(s:select(s:click(s:at.line + s:at.height + 1, s:col)), -1, 'a click outside cancels')
call TEqual(s:select(s:click(s:at.line, s:col) . "j\r"), 1, 'a click on the frame does nothing')
call TEqual(s:select(s:mouse(65, s:row, s:col) . "\r"), 3, 'the wheel moves down')
call TEqual(s:select(s:mouse(65, s:row, s:col) . s:mouse(65, s:row, s:col) . s:mouse(64, s:row, s:col) . "\r"), 3, 'and up')
call TEqual(s:select(s:mouse(64, s:row, s:col) . "\r"), 0, 'it stops at the top')
let s:bar = s:at.col + s:at.width - 2
call TEqual(s:select(s:click(s:row + s:h - 1, s:bar) . "\r"), 59, 'a click at the end of the scrollbar: the last row')
call TEqual(s:select(s:mouse(0, s:row + s:h - 1, s:bar) . s:mouse(32, s:row, s:bar) . "\r"), 0, 'drawn to its top: the first row')

call TEqual(s:select("\<PageDown>\r"), s:h, '<PageDown> a page')
call TEqual(s:select("\<PageDown>\<PageDown>\<PageUp>\r"), s:h, '<PageUp> back')
call TEqual(s:select("\<C-F>\<C-F>\<C-F>\<C-F>\<C-F>\r"), 59, 'Ctrl-F stops at the end')
call TEqual(s:select("\<C-D>\r"), s:h / 2, 'Ctrl-D half a page')

call TDone()
