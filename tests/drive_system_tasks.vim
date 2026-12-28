" Driver for test_system_tasks: runs in a pseudo-terminal (script(1)), types
" each text of $CV_DRIVE_CASES (JSON: [[line to type below, text], ...]) as a
" person would, takes the first item of the popup that opens and writes the
" lines to $CV_DRIVE_OUT.  Not a test on its own (no test_ prefix).
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:out = []
execute 'edit' fnameescape($CV_DRIVE_FILE)
call TWaitForServer()
call cavim#lsp#wait_parsed(bufnr('%'))
let s:todo = json_decode($CV_DRIVE_CASES)
let s:state = 'type'
let s:waited = 0

function! s:next(line) abort
  call add(s:out, a:line)
  call remove(s:todo, 0)
  let s:state = 'type'
endfunction

function! s:tick(timer) abort
  let s:waited += 50
  if s:state ==# 'type'
    if empty(s:todo)
      call writefile(s:out, $CV_DRIVE_OUT)
      qall!
    endif
    silent edit!
    call cursor(search(s:todo[0][0]), 1)
    call feedkeys('o' . s:todo[0][1], 't')
    let [s:state, s:waited] = ['menu', 0]
  elseif s:state ==# 'menu'
    if mode() ==# 'i' && pumvisible()
      call feedkeys((complete_info(['selected']).selected < 0 ? "\<C-n>" : '') . "\<C-y>\<Esc>", 't')
      let s:state = 'taken'
    elseif s:waited > 10000
      call feedkeys("\<Esc>", 't')
      let s:state = 'none'
    endif
  elseif mode() ==# 'n'
    call s:next(s:state ==# 'none' ? 'no menu' : trim(getline('.')))
  endif
endfunction
call timer_start(50, function('s:tick'), {'repeat': -1})
" Watchdog: never outlive the test, whatever happens above.
call timer_start(90000, {-> writefile(s:out + ['watchdog'], $CV_DRIVE_OUT) + [execute('qall!')]})
