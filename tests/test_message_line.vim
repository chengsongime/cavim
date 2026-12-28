" On one line of a terminal of 130 columns: after a rename what is left to do stands
" before the explanation, and :CvInst never asks for a key.  All of it
" is in :messages.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
call TInTerminal(expand('<sfile>:p'), 40, 130)
set nomore hidden laststatus=2
let s:dir = TCopyFixture('message_line')
let s:left = '1 other file not saved, :wall; :cvundo takes all back'

function! s:screen(lnum) abort
  return trim(join(map(range(1, &columns), 'screenstring(a:lnum, v:val)'), ''))
endfunction
" The last line after a:command; g:whole is what :messages has.  A message that wraps
" puts the status line up.
function! s:run(command) abort
  messages clear
  redraw!
  execute a:command
  " (As when the command is over: an edit behind the message would clear it.)
  redraw
  let g:whole = split(execute('messages'), "\n")[-1]
  let g:wrapped = s:screen(&lines - 1) !~# '\V' . expand('%:t')
  return s:screen(&lines)
endfunction
function! s:rename(file, pattern, name) abort
  execute 'buffer' bufnr(s:dir . '/' . a:file)
  call search(a:pattern, 'cw')
  return s:run('CvRename ' . a:name)
endfunction

execute 'edit' fnameescape(s:dir . '/top.sv')
execute 'edit' fnameescape(s:dir . '/timer.sv')
call TTrue(TWaitForServer(), 'server ready')

" --- a rename of a port ---------------------------------------------------------------
let s:port = '(this port only: the nets connected to it keep their names)'
let s:said = s:rename('timer.sv', 'output logic \zs\h', 'expirex_o')
call TTrue(stridx(s:said, '[Cavim] Rename: expired_o -> expirex_o, ') == 0, 'what was done: ' . s:said)
call TTrue(stridx(s:said, 'in 2 files; ' . s:left) > 0, 'and what is left to do, on the screen: ' . s:said)
call TEqual(g:whole[-len(s:port) :], s:port, 'the explanation is behind it in :messages')
call TFalse(g:wrapped, 'one line')

" Names so long that both do not fit: what is left to do comes first.
let s:long = 'expired_since_the_last_read_of_the_status_o'
let s:said = s:rename('timer.sv', 'output logic \zs\h', s:long)
call TTrue(stridx(s:said, '[Cavim] Rename: ' . s:left . '; expirex_o -> ' . s:long[:20]) == 0, 'long names: ' . s:said)
call TTrue(stridx(g:whole, '[Cavim] Rename: expirex_o -> ' . s:long . ', ') == 0 && stridx(g:whole, '; ' . s:left . ' ' . s:port) > 0, ':messages: ' . g:whole)

" The server's own notice stands in place of the names, and is cut in place of the rest.
let s:said = s:rename('timer.sv', 'output logic \zstick_o', 'beat_o')
call TTrue(stridx(s:said, '[Cavim] Rename: ' . s:left . '; 1 place(s) in `ifdef branches') == 0, 'a long notice: ' . s:said)
call TEqual(g:whole, '[Cavim] Rename: 1 place(s) in `ifdef branches this configuration leaves out; ' . s:left, ':messages has it as it was')
call TFalse(g:wrapped, 'one line, too')

" Places that keep the old name.
let s:sid = matchstr(filter(split(execute('scriptnames'), "\n"), 'v:val =~# "autoload/cavim/rename\\.vim$"')[0], '\d\+')
let s:Show = function('<SNR>' . s:sid . '_show')
let s:notice = {'summary': '', 'locations': [s:dir . '/top.sv:7: x']}
let s:said = s:run('call s:Show(s:notice, "; " . s:left)')
call TTrue(stridx(s:said, '[Cavim] Rename: ' . s:left . '; 1 unresolved rename location(s)') == 0, 'places left: ' . s:said)
call cavim#ui#close_preview()

" --- :CvInst ------------------------------------------------------------------------------
execute 'edit' fnameescape(s:dir . '/mine.sv')
for s:i in range(100)
  if index(cavim#inst#modules(), 'arb_tree') >= 0 | break | endif
  sleep 100m
endfor
call cursor(6, 1)
let s:said = s:run('CvInst arb_tree')
call TMatch(g:whole, '^\[Cavim\] Inst arb_tree: default kept for .*, connected by name: NumIn, LockIn$', 'all of it in :messages')
call TTrue(strdisplaywidth(g:whole) > &columns, 'which is longer than the screen')
call TTrue(stridx(s:said, '[Cavim] Inst arb_tree: default kept for ') == 0 && s:said =~# '…$', 'one line on the screen: ' . s:said)
call TFalse(g:wrapped, 'no "Press ENTER"')
call TTrue(search('\.NumIn\s*(NumIn)', 'nw') > 0, 'the instance is written')
call TDone('test_message_line')
