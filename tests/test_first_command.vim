" The first command typed after the diagnostics of a new Vim have come does not
" wait for a key (patch lsp/0023).  It did in about every other start, so
" several are tried.  A real Vim in a terminal.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

call TTrue(has('terminal'), 'a Vim with terminal windows')
let s:dir = TCopyFixture('lint_all')

" Whether the screen of the terminal gets to match what.
function! s:wait(term, what, seconds) abort
  let l:start = reltime()
  while reltimefloat(reltime(l:start)) < a:seconds
    if join(map(range(1, 24), 'term_getline(a:term, v:val)'), "\n") =~# a:what
      return 1
    endif
    sleep 5m
  endwhile
  return 0
endfunction

for s:i in range(1, 14)
  let s:term = term_start([v:progpath, '--cmd', 'let g:cv_test_cfg = {"diag_virtual_text": 1}', '-Nu', g:cv_root . '/tests/minimal.vim', '-i', 'NONE', '-n', 'm_top.sv'],
        \ {'term_rows': 24, 'term_cols': 80, 'cwd': s:dir, 'env': {'LC_ALL': 'C.UTF-8'}})
  " The diagnostic, shown behind its line.
  call TTrue(s:wait(s:term, '\[naming\]', 30), 'start ' . s:i . ': diagnostics')
  sleep 30m
  call term_sendkeys(s:term, ":let g:x = 1\<CR>")
  call TTrue(!s:wait(s:term, 'Press ENTER', 0.1), 'start ' . s:i . ': no key to press')
  call term_sendkeys(s:term, "\<C-\>\<C-N>:qa!\<CR>")
  let s:t0 = reltime()
  while term_getstatus(s:term) !~# 'finished' && reltimefloat(reltime(s:t0)) < 10
    sleep 10m
  endwhile
  only!
  execute 'bwipeout!' s:term
endfor
call TDone('test_first_command')
