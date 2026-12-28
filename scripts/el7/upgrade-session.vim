" One session of the user in upgrade-test.sh: with version old, new and old
" again ($UP_STEP 1, 2, 3).  Each finds what the ones before left, and leaves
" more.  Writes "ok NAME" or "BAD NAME: what" to $UP_OUT, "done" at the end.
set nomore
let s:step = str2nr($UP_STEP)
function! s:check(name, good, what) abort
  call writefile([a:good ? 'ok ' . a:name : 'BAD ' . a:name . ': ' . string(a:what)], $UP_OUT, 'a')
endfunction
function! s:wait(expr) abort
  let l:t = reltime()
  while !eval(a:expr) && reltimefloat(reltime(l:t)) < 60
    sleep 50m
  endwhile
  return eval(a:expr)
endfunction
try
  " The settings of ~/.vimrc.
  call s:check('settings', get(cavim#config(), 'lint_all_confirm_files', 0) == 7 && &scrolloff == 7, [get(g:, 'cavim', 'no g:cavim'), &scrolloff])
  let g:cavim.test_confirms = [1, 1, 1, 1]
  edit rtl/top.sv
  call s:check('server', s:wait("get(cavim#lsp#server(), 'ready', 0)"), execute('messages'))
  let s:n = 0
  function! s:indexed() abort
    call cavim#index#invalidate()
    let s:n = len(get(cavim#index#get(cavim#lsp#buffer_uri(), []), 'instances', []))
    return s:n >= 4
  endfunction
  let s:t = reltime()
  while !s:indexed() && reltimefloat(reltime(s:t)) < 60
    sleep 100m
  endwhile
  call s:check('index', s:n == 4, s:n)   " top and three instances

  " Undo of the sessions before: back to the first text, and forward again.
  let s:now = getline(1, '$')
  call s:check('undo history', undotree().seq_last == s:step - 1, undotree().seq_last)
  silent earlier 1000f
  call s:check('undo', getline(1, '$') ==# readfile($UP_FIRST), getline(1, 3))
  silent later 1000f
  call s:check('redo', getline(1, '$') ==# s:now, getline(1, 3))

  " Favourites: those of the sessions before, and one more.
  let s:root = fnamemodify('.', ':p:h')
  let s:names = {-> sort(map(copy(cavim#fav#load(s:root)), 'get(v:val, "signal", "?")'))}
  let s:want = ['sig_a', 'sig_b', 'sig_c']
  call s:check('favourites', s:names() ==# s:want[: s:step - 2][: s:step == 1 ? -4 : -1], s:names())
  call cursor(1, 1)
  call search('\<' . s:want[s:step - 1] . '\>')
  CvFav
  call s:check('a new favourite', s:names() ==# s:want[: s:step - 1], [s:names(), execute('messages')])

  " Accepted lint messages stay accepted.
  Lint
  call s:check('lint', len(getqflist()) > 0, 'nothing found')
  cclose
  if s:step == 1
    LintBaseline
  endif
  call setqflist([])
  LintNew
  call s:check('lint baseline', len(getqflist()) == 0, getqflist())
  cclose

  call append(1, '// session ' . s:step)
  silent write
  call s:check('no errors', execute('messages') !~# '\v(^|\n)E\d+:', execute('messages'))
catch
  call s:check('session', 0, v:exception . ' ' . v:throwpoint)
endtry
call writefile(['done'], $UP_OUT, 'a')
qall!
