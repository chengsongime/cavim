" How long everyday actions hold up Vim, in ms: from the first key until Vim
" has done everything it was asked to and has drawn the screen.
" Loaded by run-perf.sh with PERF_ACTIONS=1; environment:
"   PERF_TOP  file with an instance on the first line that matches PERF_AT
"   PERF_BIG  another file of the project     PERF_OUT  result file
execute 'source' fnameescape(g:cv_root . '/tests/lib.vim')
set lines=48 columns=150
let s:out = []
let s:rounds = 5

function! s:log(name, times) abort
  let l:t = sort(copy(a:times), 'f')
  call add(s:out, printf('%-34s median %7.1f  max %7.1f', a:name, l:t[len(l:t) / 2], l:t[-1]))
  call writefile(s:out, $PERF_OUT)
endfunction

" Run a:cmd s:rounds times; a:before and a:after are not measured.
function! s:do(name, cmd, ...) abort
  let l:times = []
  for l:i in range(get(a:, 3, s:rounds))
    execute get(a:, 1, '')
    redraw
    let l:t = reltime()
    execute a:cmd
    redraw
    call add(l:times, reltimefloat(reltime(l:t)) * 1000)
    execute get(a:, 2, '')
    " let the replies and timers of this round finish
    sleep 60m
  endfor
  call s:log(a:name, l:times)
endfunction

let s:t = reltime()
execute 'edit' fnameescape($PERF_TOP)
redraw
call s:log('open the first file', [reltimefloat(reltime(s:t)) * 1000])
call TWaitForServer(60000)
call s:log('until the server is ready', [reltimefloat(reltime(s:t)) * 1000])
" the project index: a second of quiet
sleep 1500m
let s:top = bufnr('%')
let s:at = search(empty($PERF_AT) ? '^\s*\zs\k\+\s\+\%(#\s*(\|u_\k\+\)' : $PERF_AT, 'w')
let s:pos = getcurpos()
let s:here = 'buffer ' . s:top . ' | call setpos(".", s:pos)'
let s:copy = tempname() . '.v'

call s:do('open another file', 'edit ' . fnameescape($PERF_BIG), s:here, 'bwipeout! ' . fnameescape($PERF_BIG) . ' | ' . s:here)
execute 'edit' fnameescape($PERF_BIG)
sleep 500m
let s:big = bufnr('%')
call s:do('switch buffer', 'buffer ' . s:big, s:here)
execute s:here
call s:do('split and close', 'split | redraw | close')
call s:do('gd', 'normal gd', s:here)
call s:do('gr', 'normal gr', s:here, 'cclose | lclose')
call s:do('K', 'normal K', s:here, 'call popup_clear(1)')
call s:do(':LspHover', 'LspHover', s:here, 'call popup_clear(1)')
call s:do(':w unchanged', 'silent write', s:here)
call s:do('x', 'normal! x', s:here, 'undo')
call s:do('dd and u', 'normal! ddu', s:here)
call s:do('o text <Esc>', "normal! owire a;\<Esc>", s:here, 'undo')
call s:do('x and :w', 'execute "normal! x" | silent write', s:here, 'undo | silent write')
call s:do('code actions', 'let g:cavim.test_selects = [-1] | CvAction', s:here)
call s:do(':RtlTree and close', 'RtlTree | redraw | call cavim#tree#close()', s:here)
call s:do(':CvOutline', 'CvOutline', s:here, 'cclose | lclose | only')
call s:do(':CvDriver', 'CvDriver', s:here, 'cclose | lclose | only')
call s:do(':Lint', 'Lint', s:here, 'cclose')
call s:do(']d', 'normal ]d', s:here)
call s:do(':Format', 'Format', s:here, 'silent undo')
execute 'buffer' s:big
call s:do('big: x', 'normal! x', '200', 'undo')
call s:do('big: :w unchanged', 'silent write', '200')
call s:do('big: :Format', 'Format', '200', 'silent undo', 3)
call s:do('big: undo of it', 'silent undo', 'Format', '', 3)
call s:do('big: fold all, open all', 'normal! zM' . "\<C-l>" . 'zR')
call s:do('big: / search', "call search('endmodule', 'w') | redraw | call search('always', 'w')", '1')
let s:t = reltime()
let g:perf_quit = s:t
autocmd VimLeave * call add(s:out, printf('%-34s %14.1f', 'quit', reltimefloat(reltime(g:perf_quit)) * 1000))
      \ | call writefile(s:out, $PERF_OUT)
qall!
