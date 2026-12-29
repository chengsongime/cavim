" Driver for test_complete_keys: runs in a pseudo-terminal (script(1)) and
" plays each case of $CV_DRIVE_CASES (JSON, lists of [keys, state to wait
" for], the keys as in a string with double quotes) below the declaration in $CV_DRIVE_FILE.  Writes one JSON line per case
" to $CV_DRIVE_OUT: {'seen': what each step met, 'text': the lines below}.  Not
" a test on its own (no test_ prefix).
"   menu    the completion menu has FIFO.  Just after the start the server may not
"           have read its file yet: the last character is typed again then.
"   asked   as menu, but it is asked for again with <C-x><C-o>
"   space   as asked, with <C-Space>
"   has X   as menu, with the entry X
"   shut    it is closed, and still is after the server has answered all that
"           was asked until then
"   inst    an instance name is in the text
"   normal  Normal mode
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set noswapfile
let s:out = []
execute 'edit' fnameescape($CV_DRIVE_FILE)
call TWaitForServer()
call cavim#lsp#wait_parsed(bufnr('%'))
let s:cases = json_decode($CV_DRIVE_CASES)
let s:steps = []
let s:seen = []
let s:want = ''
let s:asked = 0
let s:waited = 0

function! s:reached() abort
  if index(['menu', 'asked', 'space'], s:want) >= 0 || s:want =~# '^has '
    let l:word = s:want =~# '^has ' ? s:want[4:] : 'FIFO'
    if pumvisible() && !empty(filter(complete_info(['items']).items, 'v:val.word ==# l:word'))
      return 1
    elseif s:waited % 1000 == 0
      call feedkeys(s:want ==# 'menu' || s:want =~# '^has ' ? "\<BS>" . matchstr(getline('.'), '.$')
            \ : s:want ==# 'space' ? "\<C-@>" : "\<C-x>\<C-o>", 't')
    endif
    return 0
  elseif s:want ==# 'inst'
    return search('\<U_FIFO\>', 'nw') > 0
  elseif s:want ==# 'normal'
    return mode() ==# 'n'
  endif
  if !s:asked
    if !pumvisible() && &eventignore !~# 'TextChangedI'
      " What a TextChangedI of the closed menu asked is answered before this.
      call cavim#lsp#execute('lazyverilog.moduleNames', ['FI'])
      let s:asked = 1
    endif
    return 0
  endif
  let s:asked += 1
  return s:asked > 3
endfunction

function! s:tick(timer) abort
  let s:waited += 50
  if !empty(s:want)
    if !s:reached() && s:waited < 15000
      return
    endif
    call add(s:seen, s:waited < 15000 ? s:want . (s:want ==# 'shut' && pumvisible() ? ': open again' : '') : 'no ' . s:want)
    let s:want = ''
  endif
  if empty(s:steps)
    if !empty(s:seen)
      call add(s:out, json_encode({'seen': s:seen, 'text': getline(search('^logic \[7:0\] i_data', 'nw') + 1, '$')}))
    endif
    if empty(s:cases)
      call writefile(s:out, $CV_DRIVE_OUT)
      qall!
    endif
    let s:steps = remove(s:cases, 0) + [['\<Esc>', 'normal']]
    let s:seen = []
    silent edit!
    call cursor(search('^logic \[7:0\] i_data', 'w'), 1)
  endif
  let [l:keys, s:want] = remove(s:steps, 0)
  let [s:waited, s:asked] = [0, 0]
  call feedkeys(eval('"' . l:keys . '"'), 't')
endfunction
call timer_start(50, function('s:tick'), {'repeat': -1})
" Watchdog: never outlive the test, whatever happens above.
call timer_start(90000, {-> writefile(s:out + ['watchdog'], $CV_DRIVE_OUT) + [execute('qall!')]})
