" Commands that say what they are doing and then what came out end on one line
" at 80 columns, without "Press ENTER", and so does the start
" with a setting that is wrong.  A real Vim in a terminal.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

call TTrue(has('terminal'), 'a Vim with terminal windows')
let s:dir = TCopyFixture('lint_all')
let s:out = s:dir . '/out'
" The Vim in the terminal: ":Ask expr" writes the value of expr to s:out.
let s:vimrc = s:dir . '/ask.vim'
call writefile(['source ' . fnameescape(g:cv_root . '/tests/minimal.vim'),
      \ 'command! -nargs=1 Ask call writefile([string(eval(<q-args>))], ' . string(s:out) . ')'], s:vimrc)

" C.UTF-8 does not exist on CentOS 7.
let s:utf8 = index(systemlist('locale -a'), 'C.UTF-8') >= 0 || index(systemlist('locale -a'), 'C.utf8') >= 0
      \ ? 'C.UTF-8' : 'en_US.UTF-8'
function! s:start(cfg, ...) abort
  let s:term = term_start([v:progpath, '-Nu', s:vimrc, '-i', 'NONE', '-n', '--cmd',
        \ 'let g:cv_test_cfg = ' . string(a:cfg)] + (a:0 ? ['-c', 'set encoding=latin1'] : []) + ['m_top.sv'], {'term_rows': 24, 'term_cols': 80, 'cwd': s:dir,
        \ 'env': {'LC_ALL': a:0 ? a:1 : s:utf8, 'LANGUAGE': ''}})
endfunction
function! s:screen() abort
  return join(map(range(1, 24), 'term_getline(s:term, v:val)'), "\n")
endfunction
" Wait until the last row says something that matches; that row.
function! s:last(pat) abort
  let l:start = reltime()
  while term_getline(s:term, 24) !~# a:pat && reltimefloat(reltime(l:start)) < 30
    sleep 20m
  endwhile
  return term_getline(s:term, 24)
endfunction
function! s:ask(expr) abort
  call delete(s:out)
  call term_sendkeys(s:term, ':Ask ' . a:expr . "\<CR>")
  let l:start = reltime()
  " (The file is there before the answer is in it.)
  while getfsize(s:out) <= 0 && reltimefloat(reltime(l:start)) < 5
    sleep 10m
  endwhile
  sleep 20m
  return filereadable(s:out) ? eval(readfile(s:out)[0]) : ''
endfunction
function! s:quit() abort
  call term_sendkeys(s:term, "\<C-\>\<C-N>:qa!\<CR>")
  let l:start = reltime()
  while term_getstatus(s:term) !~# 'finished' && reltimefloat(reltime(l:start)) < 10
    sleep 20m
  endwhile
endfunction

call s:start({'auto_confirm': 0, 'lint_baseline_dir': s:dir . '/a_baseline_directory_with_a_long_name'})
let s:t0 = reltime()
while s:ask('get(cavim#lsp#server(), "ready", 0) ? 1 : 0') isnot 1 && reltimefloat(reltime(s:t0)) < 30
  sleep 100m
endwhile

call TEqual(s:ask('&encoding'), 'utf-8', 'a UTF-8 Vim')
" Two messages of one command (:cvprojectswitch, :cvupdate): the second stands
" on the last row and both are in :messages; a warning before it is not lost.
call term_sendkeys(s:term, ":call cavim#ui#echo('first')|call cavim#ui#echo('second')\<CR>")
call TMatch(s:last('Press ENTER\|second\>'), 'second\>', 'two plain messages: the last one')
call TTrue(s:screen() !~# 'Press ENTER', 'two plain messages: no key to press')
call TMatch(s:ask('execute("messages")'), 'first.*second', 'both kept')
call term_sendkeys(s:term, ":call cavim#ui#warn('careful')|call cavim#ui#echo('done')\<CR>")
call TMatch(s:last('Press ENTER'), 'Press ENTER', 'a warning and a message: both to read')
call term_sendkeys(s:term, "\<CR>\<C-L>")
while s:screen() =~# 'Press ENTER' | sleep 20m | endwhile
for [s:cmd, s:pat, s:kept] in [
      \ ['lintall', 'LintAll: \d', 'LintAll: \d'],
      \ ['lintbaseline', 'LintBaseline: ', 'LintBaseline: '],
      \ ['lintnew', 'LintNew: 0 shown, 2 current. new=0', 'new=0 existing=2 resolved=0'],
      \ ['lintnew all', 'LintNew: 2 shown, 2 current. new=0 existing=2', 'new=0 existing=2 resolved=0 naming=2'],
      \ ['lintreport', 'LintReport: 2 shown', 'LintReport: 2 shown'],
      \ ['lint', 'Lint: ', 'Lint: '],
      \ ['lintreport width', 'LintReport: 0', 'LintReport: 0 shown, 2 current']]
  call term_sendkeys(s:term, ":messages clear\<CR>\<C-L>:" . s:cmd . "\<CR>")
  call TMatch(s:last('Press ENTER\|' . s:pat), s:pat, ':' . s:cmd . ': its result is on the last row')
  call TTrue(s:screen() !~# 'Press ENTER', ':' . s:cmd . ': no key to press')
  call TMatch(s:ask('execute("messages")'), s:kept, ':' . s:cmd . ': all of it in :messages')
  call term_sendkeys(s:term, ":cclose\<CR>")
endfor

" The location list that opens does not say its name after a warning.
call s:ask('execute("hide edit m_sub.sv | call append(1, \"    input  logic i_new,\")")')
for [s:cmd, s:pat] in [['CvImpact m_sub', '^\[Cavim\] CvImpact m_sub .*1/1 instances affected'], ['CvLoad m_top.i_clk', '^:CvLoad m_top']]
  call term_sendkeys(s:term, ":lclose\<CR>\<C-L>:call cavim#ui#warn('careful')\<CR>")
  call s:last('careful')
  call term_sendkeys(s:term, ':' . s:cmd . "\<CR>")
  let s:t0 = reltime()
  while s:screen() !~# 'Press ENTER' && s:screen() !~# '\[Location List\].*\n.*\S' && reltimefloat(reltime(s:t0)) < 30
    sleep 50m
  endwhile
  call TMatch(s:last('Press ENTER\|' . s:pat), s:pat, ':' . s:cmd . ': the last row')
  call TTrue(s:screen() !~# 'Press ENTER', ':' . s:cmd . ': no key to press')
  call TEqual(s:ask("getwininfo()->filter('v:val.loclist')->len()"), 1, ':' . s:cmd . ' opened its list')
endfor
call s:ask('execute("lclose | edit! | hide edit m_top.sv")')

" ---- warnings and errors longer than the screen: cut there, whole in :messages ----
let s:long = repeat('a word ', 30)
for s:kind in ['warn', 'error']
  call term_sendkeys(s:term, ":messages clear\<CR>\<C-L>:call cavim#ui#" . s:kind . "('Long " . s:kind . ": '. repeat('a word ', 30) . 'end')\<CR>")
  " (Not the typed command, which has the same words.)
  call TMatch(s:last('Press ENTER\|^\[Cavim\] Long ' . s:kind), '^\[Cavim\] Long ' . s:kind . ': a word .*…', s:kind . '(): cut on the last row')
  call TTrue(s:screen() !~# 'Press ENTER', s:kind . '(): no key to press')
  call TMatch(s:ask('execute("messages")'), 'Long ' . s:kind . ': ' . s:long . 'end', s:kind . '(): all of it in :messages')
endfor

" ---- a preview longer than its window: the prompt counts the lines out of sight ----
call term_sendkeys(s:term, "\<C-L>:call cavim#ui#preview('X Preview', map(range(1, 60), '\"wire w_\" . v:val')) | "
      \ . "call cavim#ui#confirm('Apply it?')\<CR>")
call TMatch(s:last('j/k scroll'), '^Apply it?  \[y\] Apply    \[n / Esc / q\] Cancel   (+\d\+ lines, j/k scroll)', 'the prompt: more lines')
call TTrue(s:screen() !~# 'wire w_60', 'the last line is out of sight')
call term_sendkeys(s:term, 'G')
call TMatch(s:last('Cancel   (j/k'), '\[n / Esc / q\] Cancel   (j/k scroll)', 'at the end: no more lines')
call TMatch(s:screen(), 'wire w_60', 'the last line can be read')
call term_sendkeys(s:term, 'n')
call TEqual(s:ask('1+1'), 2, 'answered')
call s:quit()

" ---- g:cavim.extras = 0 ----
call s:start({'extras': 0})
let s:t0 = reltime()
while s:screen() !~# 'Press ENTER\|All\|Top' && reltimefloat(reltime(s:t0)) < 30
  sleep 50m
endwhile
call TTrue(s:screen() !~# 'Press ENTER', 'extras = 0: starts without a key to press')
call TTrue(s:screen() !~# 'E121\|Error detected', 'and without an error')
call TMatch(s:ask('execute("messages")'), "g:cavim.extras must be a dictionary, e.g. {'enable': 0}", 'it says what is wrong')
call TEqual(s:ask('cavim#config().extras.enable'), 0, 'and is taken as off')
call s:quit()

" ---- without a UTF-8 locale ----
call s:start({'auto_confirm': 0, 'lint_baseline_dir': s:dir . '/a_baseline_directory_with_a_long_name'}, 'C')
let s:t0 = reltime()
while s:ask('get(cavim#lsp#server(), "ready", 0) ? 1 : 0') isnot 1 && reltimefloat(reltime(s:t0)) < 30
  sleep 100m
endwhile
call TEqual(s:ask('&encoding'), 'latin1', 'one byte a character')
for [s:cmd, s:pat] in [['lintnew', 'LintNew: 0 shown, 2 current'], ['lintnew all', 'LintNew: 2 shown, 2 current']]
  call term_sendkeys(s:term, ":messages clear\<CR>\<C-L>:" . s:cmd . "\<CR>")
  call TMatch(s:last('Press ENTER\|' . s:pat), s:pat, ':' . s:cmd . ' in latin1: its result is on the last row')
  call TTrue(s:screen() !~# 'Press ENTER', ':' . s:cmd . ' in latin1: no key to press')
endfor
for s:kind in ['warn', 'error']
  call term_sendkeys(s:term, ":messages clear\<CR>\<C-L>:call cavim#ui#" . s:kind . "('Long " . s:kind . ": '. repeat('a word ', 30) . 'end')\<CR>")
  call TMatch(s:last('Press ENTER\|Long ' . s:kind), '^\[Cavim\] Long ' . s:kind . ': a word .*\~', s:kind . '() in latin1: cut on the last row')
  call TTrue(s:screen() !~# 'Press ENTER', s:kind . '() in latin1: no key to press')
endfor
call s:quit()
call TDone('test_no_hit_enter')
