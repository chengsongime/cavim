" Driver for test_backspace: runs in a pseudo-terminal (script(1)) whose stdin
" is the FIFO $CV_DRIVE_FIFO, so what is written there arrives as the keys of
" the terminal do.  Below the declaration in $CV_DRIVE_FILE it plays the cases
" of $CV_DRIVE_CASES (JSON, lists of [keys to feed, bytes the terminal sends
" once the completion menu is open, the line that is waited for]) and writes the
" lines it got to $CV_DRIVE_OUT.  Not a test on its own (no test_ prefix).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set noswapfile
execute 'edit' fnameescape($CV_DRIVE_FILE)
call TWaitForServer()
call cavim#lsp#wait_parsed(bufnr('%'))
let s:cases = json_decode($CV_DRIVE_CASES)
let s:out = []
let s:state = 'next'
let s:waited = 0

function! s:next() abort
  if empty(s:cases)
    call writefile(s:out + [cavim#backspace#status()], $CV_DRIVE_OUT)
    qall!
  endif
  let s:case = remove(s:cases, 0)
  silent edit!
  call cursor(search('^logic \[7:0\] i_data', 'w'), 1)
  call feedkeys(eval('"' . s:case[0] . '"'), 't')
  let [s:state, s:waited] = ['menu', 0]
endfunction

function! s:tick(timer) abort
  let s:waited += 50
  if s:state ==# 'next'
    if mode() ==# 'n'
      call s:next()
    endif
  elseif s:state ==# 'menu'
    if pumvisible() || s:waited > 15000
      call writefile([s:case[1]], $CV_DRIVE_FIFO, 'b')
      let [s:state, s:waited] = [pumvisible() ? 'sent' : 'no menu', 0]
    elseif s:waited % 1000 == 0
      " Just after the start the server may not have read its file yet.
      call feedkeys("\<C-h>" . matchstr(getline('.'), '.$'), 'nt')
    endif
  elseif getline('.') ==# s:case[2] || s:waited > 5000
    call add(s:out, (s:state ==# 'sent' ? '' : s:state . ': ') . strtrans(getline('.')))
    call feedkeys("\<Esc>", 't')
    let s:state = 'next'
  endif
endfunction
call timer_start(50, function('s:tick'), {'repeat': -1})
" Watchdog: never outlive the test, whatever happens above.
call timer_start(60000, {-> writefile(s:out + ['watchdog'], $CV_DRIVE_OUT) + [execute('qall!')]})
