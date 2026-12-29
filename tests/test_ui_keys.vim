" The picker is a popup menu driven by keys, and a
" confirmation is answered with a key (no GUI dialog); an open preview shows
" the key guide.  Driven with real typed keys (no test hooks).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let g:cavim = {}
" a lone <Esc> must not wait for an escape sequence (stdin is /dev/null)
set ttimeout ttimeoutlen=10 notimeout

function! s:confirm(keys, ...) abort
  call feedkeys(a:keys, 't')
  return call('cavim#ui#confirm', ['Apply it?'] + a:000)
endfunction

" --- confirm ---------------------------------------------------------------------
call TEqual(s:confirm('y'), 1, 'y applies')
call TEqual(s:confirm('Y'), 1, 'Y applies')
call TEqual(s:confirm('a'), 1, 'the first button''s letter (Apply) applies')
call TEqual(s:confirm('n'), 0, 'n cancels')
call TEqual(s:confirm('q'), 0, 'q cancels')
" <F3> after <Esc>: ends the escape-sequence wait; the next prompt ignores it
call TEqual(s:confirm("\<Esc>\<F3>"), 0, 'Esc cancels')
call TEqual(s:confirm('c'), 0, 'the other button''s letter (Cancel) cancels')
call TEqual(s:confirm("x\<F3>y"), 1, 'other keys are ignored until an answer')
call TEqual(s:confirm("\r"), 1, '<CR>: default button 1 = Apply')
call TEqual(s:confirm("\r", "&Apply\n&Cancel", 2), 0, '<CR>: default button 2 = Cancel')
call TEqual(s:confirm('s', "&Save all\n&Cancel"), 1, 'custom buttons: S accepts')
call TEqual(s:confirm('y', "&Yes\n&No"), 1, 'Yes/No: y')
call TEqual(s:confirm('n', "&Yes\n&No"), 0, 'Yes/No: n')
call TEqual(cavim#ui#confirm_keys("&Apply and save\n&Cancel"),
      \ '[y] Apply and save    [n / Esc / q] Cancel', 'key guide text')
call feedkeys('y', 't')
call TEqual(cavim#ui#confirm("These files:\n  a.sv\n  b.sv\n\nApply?"), 1, 'multi-line question')
" The keys stand below a list of files, not behind its last row.
call feedkeys('n', 't')
let s:shown = execute('call cavim#ui#confirm("Undo in 2 file(s)?\n  a.sv\n  b.sv", "&Undo\n&Cancel", 2)')
call TMatch(s:shown, '\n  b\.sv\n\+\[y\] Undo    \[n / Esc / q\] Cancel', 'the keys on a line of their own')

"" a key that means nothing does not print a long question again
call feedkeys('xz5y', 't')
let s:said = execute("let s:answer = cavim#ui#confirm(\"These files:\\n  a.sv\\n  b.sv\\n\\nApply?\")")
call TEqual([s:answer, count(s:said, 'a.sv')], [1, 1], 'printed once')

" an open preview gets the key guide once
let s:win = cavim#ui#preview('X Preview', ['Will add:', '  logic w;'])
call TEqual(s:confirm('n'), 0, 'with a preview: n cancels')
let s:pl = getbufline(winbufnr(s:win), 1, '$')
call TEqual(s:pl[-2:], ['', '  [y] Apply    [n / Esc / q] Cancel'], 'preview ends with the key guide')
call s:confirm('n')
call TEqual(len(getbufline(winbufnr(s:win), 1, '$')), len(s:pl), 'the guide is added once')
call cavim#ui#close_preview()

" a preview longer than its window can be read before the answer
set lines=40
let s:text = map(range(1, 60), '"  logic w_" . v:val . ";"')
let s:win = cavim#ui#preview('X Preview', s:text)
" The keys, then the answer; the lines seen when the answer was given.
function! s:scrolled(keys, ...) abort
  call win_execute(s:win, 'normal! gg')
  call feedkeys(a:keys . (a:0 ? a:1 : 'n'), 't')
  let l:r = cavim#ui#confirm('Apply it?')
  return [l:r, line('w0', s:win), line('w$', s:win)]
endfunction
let s:h = 20
call TEqual(s:scrolled(''), [0, 1, s:h], 'opens at the top')
call TEqual(len(getbufline(winbufnr(s:win), 1, '$')), 62, '60 lines and the key guide')
call TEqual(s:scrolled('jjj'), [0, 4, s:h + 3], 'j scrolls a line')
call TEqual(s:scrolled("\<Down>\<Down>k"), [0, 2, s:h + 1], 'so does <Down>, k back')
call TEqual(s:scrolled("\<C-D>"), [0, 11, 30], 'Ctrl-D half a window')
call TEqual(s:scrolled("\<C-D>\<C-U>"), [0, 1, s:h], 'Ctrl-U back')
call TEqual(s:scrolled("\<PageDown>"), s:scrolled("\<C-F>"), '<PageDown> as Ctrl-F')
call TTrue(s:scrolled("\<C-F>")[1] > 15, 'Ctrl-F a window')
call TEqual(s:scrolled("\<C-F>\<C-F>\<C-F>\<C-F>\<C-F>jjj"), [0, 43, 62], 'stops at the end')
call TEqual(s:scrolled('G'), [0, 43, 62], 'G: the end')
call TEqual(s:scrolled('Gg'), [0, 1, s:h], 'g: the start')
call TEqual(s:scrolled("\<ScrollWheelDown>"), [0, 4, s:h + 3], 'the mouse wheel')
call TEqual(s:scrolled('jj', 'y'), [1, 3, s:h + 2], 'y still applies')
call TEqual(s:scrolled('B')[1:], [1, s:h], 'other keys are still ignored')
call feedkeys('k', 't')
call TEqual(cavim#ui#confirm_choice('Which?', "&Gate\n&Keep"), 2, 'a letter of a button answers, it does not scroll')
call cavim#ui#close_preview()

" the test hook still answers first and still sees the guide in the preview
let s:win = cavim#ui#preview('X Preview', ['line'])
let g:cavim.test_confirms = [1]
call TEqual(cavim#ui#confirm('Apply it?'), 1, 'test hook answers')
call TMatch(getbufline(winbufnr(s:win), '$')[0], '\[y\] Apply', 'guide shown with the hook too')
call cavim#ui#close_preview()
unlet g:cavim.test_confirms

" --- select ----------------------------------------------------------------------
let s:items = ['u_core', 'u_fifo', 'u_uart', 'u_fifo_tx']
function! s:select(keys) abort
  call feedkeys(a:keys, 't')
  return cavim#ui#select(s:items, 'Select instance:')
endfunction
call TEqual(s:select("\r"), 0, '<CR> picks the first')
call TEqual(s:select("j\r"), 1, 'j moves down')
call TEqual(s:select("\<Down>\<Down>\r"), 2, '<Down> moves down')
call TEqual(s:select("k\r"), 3, 'k from the top wraps to the last')
call TEqual(s:select("jj\<Up>\r"), 1, '<Up> moves up')
call TEqual(s:select("\<C-N>\<C-N>\<C-P>\r"), 1, '<C-N>/<C-P>')
call TEqual(s:select('3'), 2, 'a digit picks that item at once')
call TEqual(s:select("uar\r"), 2, 'typing filters (uar -> u_uart)')
call TEqual(s:select("fifo\<Down>\r"), 3, 'filter, then move within the matches')
call TEqual(s:select("/uar\r"), 2, 'a / typed first, as for a search, is not part of the filter')
call TEqual(s:select("FIFO_T\r"), 3, 'the filter ignores case')
call TEqual(s:select("uaX\<BS>r\r"), 2, '<BS> edits the filter')
call TEqual(s:select("zzz\r"), -1, 'no match: <CR> cancels')
call TEqual(s:select("\<Esc>\<F3>"), -1, 'Esc cancels')
call TEqual(s:select("j\<C-C>"), -1, 'Ctrl-C cancels')
call TEqual(cavim#ui#menu_popup(), 0, 'menu closed afterwards')
call TEqual(popup_list(), [], 'no popup left over')
call TEqual(map(cavim#ui#menu_filter(['1. u_core', '2. u_fifo'], 'fi'), 'v:val[0]'), [1],
      \ 'the filter skips the number prefix')
call TEqual(map(cavim#ui#menu_filter(['1. u_core', '2. u_fifo'], '1'), 'v:val[0]'), [],
      \ 'a digit typed after text filters the names, not the numbers')
" ten items or more: a number is taken at once when no longer one is possible,
" else it moves there and <CR> takes it (12 took item 1 before)
let s:many = map(range(1, 15), '"u_ip" . v:val')
function! s:select_many(keys) abort
  call feedkeys(a:keys . "\<F3>", 't')
  let l:i = cavim#ui#select(s:many, 'Select instance:')
  let l:left = ''
  while l:left !~# "\<F3>$"
    let l:left .= getcharstr()
  endwhile
  return [l:i, strlen(l:left) - strlen("\<F3>")]
endfunction
call TEqual(s:select_many('12'), [11, 0], '12 of 15 picks item 12, no key left over')
call TEqual(s:select_many('15'), [14, 0], '15 of 15')
call TEqual(s:select_many('7'), [6, 0], '7 of 15: there is no 70, at once')
call TEqual(s:select_many("1\r"), [0, 0], '1 waits for a second digit or <CR>')
call TEqual(s:select_many("1j\r"), [1, 0], '1, then j moves on from item 1')
call TEqual(s:select_many("19\r"), [0, 0], 'there is no 19: the 9 is ignored')
call TEqual(s:select_many("1\<BS>4"), [3, 0], '<BS> takes the digit back')
call TEqual(s:select_many("03"), [2, 0], 'a leading 0 is ignored')
call TEqual(s:select_many("ip13\r"), [12, 0], 'digits after text filter')
let s:many = map(range(1, 120), '"u_ip" . v:val')
call TEqual(s:select_many('112'), [111, 0], 'three digits')
call TEqual(s:select_many("11\r"), [10, 0], 'two of three digits and <CR>')
let s:many = s:many[:9]
let g:rows = cavim#ui#menu_labels(s:many, '%s')
call TEqual([g:rows[0], g:rows[9]], [' 1. u_ip1', '10. u_ip10'], 'the names stand in one column')
call TEqual(map(cavim#ui#menu_filter(g:rows, '1'), 'v:val[0]'), [0, 9], 'the filter skips the padded numbers')
call TEqual(s:select_many('10'), [9, 0], '10 of 10')

" 7000 instances to choose from: a key that only moves leaves the rows alone
" (each took 55 ms, all rows made again)
let s:many = map(range(7000), '"tb.x_soc.x_cpu.x_gate_" . v:val')
function! s:many(keys) abort
  call feedkeys(a:keys, 't')
  let l:t = reltime()
  let l:n = cavim#ui#select(s:many, 'Which instance?')
  return [l:n, reltimefloat(reltime(l:t))]
endfunction
" The best of three: another process may take the CPU in one of them.
function! s:best(keys) abort
  return sort(map(range(3), 's:many(a:keys)'), {a, b -> a[1] < b[1] ? -1 : a[1] > b[1]})[0]
endfunction
let s:one = s:best("\r")
let s:moves = s:best(repeat('j', 100) . "\r")
call TEqual([s:one[0], s:moves[0]], [0, 100], '7000 rows: moves')
call TTrue(s:moves[1] < 10 * s:one[1], '100 moves take less than opening it ten times: ' . string([s:one, s:moves]))
call TEqual(s:many("gate_69\<Down>\r")[0], 690, '7000 rows: filter and move')
call feedkeys("j\r", 't')
call TEqual(cavim#ui#select([{'n': 'a'}, {'n': 'b'}], 'Pick:', '%s'), 1, 'dict items with a format')

" --- pick: a name from the menu, or a new one --------------------------------------
let s:ports = ['o_busy', 'o_full', 'o_valid']
function! s:pick(keys) abort
  call feedkeys(a:keys, 't')
  return cavim#ui#pick('Source output port:', s:ports)
endfunction
call TEqual(s:pick("j\r"), 'o_full', 'pick from the menu')
call TEqual(s:pick("val\r"), 'o_valid', 'pick by filter')
call TEqual(s:pick("o_fifo_full\r"), 'o_fifo_full', 'no match: <CR> takes the typed new name')
call TEqual(s:pick("o_ful\<C-E>"), 'o_ful', '<C-E> takes the typed text even when it matches')
call TEqual(s:pick("o_ful\r"), 'o_full', '<CR> with a match picks the match')
call TEqual(s:pick("\<Esc>\<F3>"), '', 'Esc: cancelled')
call TEqual(s:pick("\<C-E>\r"), 'o_busy', '<C-E> with nothing typed does nothing')
call TEqual(popup_list(), [], 'no popup left over')

call TDone('test_ui_keys')
