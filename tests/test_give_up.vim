" A lookup that has to wait for the server does not hang Vim: the next key gives
" it up and works at once.  A real Vim in a terminal gets the keys, its server
" is stopped (SIGSTOP) meanwhile.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

call TTrue(has('terminal'), 'a Vim with terminal windows')
let s:dir = tempname()
call mkdir(s:dir, 'p')
call writefile(['module leaf(input wire a);', 'endmodule', 'module top(input wire a);', '  leaf u_leaf (.a(a));',
      \ '  wire b;', '  wire c;', 'endmodule'], s:dir . '/top.sv')
call writefile(['top.sv'], s:dir . '/design.f')
call writefile(['[design]', 'vcode = "design.f"'], s:dir . '/lazyverilog.toml')
let s:out = s:dir . '/out'

let s:term = term_start([v:progpath, '-Nu', g:cv_root . '/tests/minimal.vim', '-i', 'NONE', '-n', s:dir . '/top.sv'],
      \ {'term_rows': 30, 'term_cols': 100, 'cwd': s:dir})

" Type a command that writes an expression to a file; its value, or v:none when
" the Vim in the terminal does not get to it in ms.
function! s:ask(expr, ms) abort
  call delete(s:out)
  call term_sendkeys(s:term, ':call writefile([string(' . a:expr . ')], ' . string(s:out) . ")\<CR>")
  let l:start = reltime()
  let l:lines = []
  " the file is there, and empty, a moment before its line is
  while empty(l:lines) && reltimefloat(reltime(l:start)) * 1000 < a:ms
    sleep 10m
    let l:lines = filereadable(s:out) ? readfile(s:out) : []
  endwhile
  return empty(l:lines) ? v:none : eval(l:lines[0])
endfunction
" What the terminal shows, as soon as pat is in it, else after 20 s.
function! s:screen(pat) abort
  let l:start = reltime()
  while 1
    let l:text = join(map(range(1, 30), 'term_getline(s:term, v:val)'), "\n")
    if l:text =~# a:pat || reltimefloat(reltime(l:start)) > 20
      return l:text
    endif
    sleep 20m
  endwhile
endfunction
function! s:until(expr) abort
  let l:start = reltime()
  while reltimefloat(reltime(l:start)) < 30
    if s:ask(a:expr, 3000) is 1
      return 1
    endif
    sleep 100m
  endwhile
  return 0
endfunction

call TTrue(s:until('get(cavim#lsp#server(), "ready", 0) ? 1 : 0'), 'server ready')
call TTrue(s:until('cavim#lsp#wait_parsed(bufnr("%"))'), 'parsed')
let s:pid = s:ask('job_info(cavim#lsp#server().job).process', 5000)
call TTrue(s:pid > 1, 'the pid of the server')

call term_sendkeys(s:term, ":4\<CR>^")
call TEqual(s:ask('line(".")', 5000), 4, 'on the instance')

for [s:keys, s:name] in [['K', 'K'], [":CvDriver b\<CR>", ':CvDriver'], [":RtlTree\<CR>", ':RtlTree']]
  call TSignal('STOP', s:pid)
  call term_sendkeys(s:term, s:keys)
  call TMatch(s:screen('waiting for the server'), 'waiting for the server', s:name . ': says that it waits')
  let s:line = s:keys ==# 'K' ? 5 : s:line + 1
  call term_sendkeys(s:term, 'j')
  call TEqual(s:ask('line(".")', 5000), s:line, s:name . ': the next key works while the server does not answer')
  call TSignal('CONT', s:pid)
  call TEqual(s:ask('v:errmsg', 5000), '', s:name . ': no error')
endfor

" Without a key the answer is shown.
call term_sendkeys(s:term, ":4\<CR>^K")
call TMatch(s:screen('top\.u_leaf (leaf)'), 'top\.u_leaf (leaf)', 'K shows the instance')

call term_sendkeys(s:term, "\<Esc>:qa!\<CR>")
let s:start = reltime()
while term_getstatus(s:term) !~# 'finished' && reltimefloat(reltime(s:start)) < 10
  sleep 20m
endwhile
call TMatch(term_getstatus(s:term), 'finished', 'quits')
call TDone('test_give_up')
