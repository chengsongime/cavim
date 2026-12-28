" The Backspace key deletes, whatever the terminal and an old vimrc say.
"
" Many .cshrc files of EDA sites run "stty erase ^H" while the terminal sends
" ^? for Backspace.  The shell takes both; Vim takes the erase character for
" <BS>, and ^? is then <Del> or a character to insert: with the cursor at the
" end of the line nothing is deleted.  ^? is made one more <BS>: a terminal
" that does send ^H, and the user's own maps of <BS>, stay as they are.
"
" And 'backspace' without "start" (old vimrc files: "set backspace=1") keeps
" all text from before this insert.

let s:done = 0

" Once, at the first Verilog buffer: the vimrc has been read by then.
function! cavim#backspace#attach() abort
  if s:done || !cavim#config().backspace_key
    return
  endif
  let s:done = 1
  if !s:option_ok(&backspace)
    set backspace=indent,eol,start
  endif
  if has('gui_running') || s:code('t_kb') !=# "\<C-h>"
    return
  endif
  " The Delete key: Vim has given it ^? because <BS> had ^H.
  if s:code('t_kD') ==# "\x7f"
    let &t_kD = "\<Esc>[3;*~"
  endif
  for l:map in ['map', 'map!']
    if empty(maparg("\x7f", l:map ==# 'map' ? '' : 'i'))
      execute l:map '<Char-0x7f> <BS>'
    endif
  endfor
endfunction

" The code of a key; '' in a terminal that has none (:echo &t_kb: E113).
function! s:code(name) abort
  return exists('&' . a:name) ? eval('&' . a:name) : ''
endfunction

function! s:option_ok(value) abort
  return index(['2', '3'], a:value) >= 0
        \ || a:value =~# 'indent' && a:value =~# 'eol' && a:value =~# 'start\|nostop'
endfunction

" For :CvInfo: what the terminal has registered and what is done about it.
function! cavim#backspace#status() abort
  let l:keys = has('gui_running') ? 'gui'
        \ : printf('<BS> = %s, <Del> = %s', strtrans(s:code('t_kb')), strtrans(s:code('t_kD')))
  let l:own = maparg('<BS>', 'i')
  return printf('%s, ^? %s, backspace=%s%s', l:keys,
        \ empty(maparg("\x7f", 'i')) ? 'as the terminal says' : 'is <BS> too',
        \ &backspace, empty(l:own) ? '' : ', <BS> is mapped: ' . l:own)
endfunction
