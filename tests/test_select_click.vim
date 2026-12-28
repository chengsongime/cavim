" A double click in the menu "which instance?" runs the command for that row, as its
" number does: the button that goes up behind it is no key that gives up waiting for
" the server.  A real Vim in a terminal gets the mouse, its server is
" stopped (SIGSTOP) while the button goes up.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

call TTrue(has('terminal'), 'a Vim with terminal windows')
let s:dir = tempname()
call mkdir(s:dir, 'p')
call writefile(['module leaf(input wire a, output wire b);', '  assign b = a;', 'endmodule',
      \ 'module top_a(input wire a, output wire x);', '  leaf u_one (.a(a), .b(x));', 'endmodule',
      \ 'module top_b(input wire a, output wire x);', '  leaf u_two (.a(a), .b(x));', 'endmodule'], s:dir . '/top.sv')
call writefile(['top.sv'], s:dir . '/design.f')
call writefile(['[design]', 'vcode = "design.f"'], s:dir . '/lazyverilog.toml')
let s:out = s:dir . '/out'

let s:term = term_start([v:progpath, '-Nu', g:cv_root . '/tests/minimal.vim', '-i', 'NONE', '-n',
      \ '-c', 'set mouse=a ttymouse=sgr', s:dir . '/top.sv'],
      \ {'term_rows': 30, 'term_cols': 100, 'cwd': s:dir})

function! s:ask(expr, ms) abort
  call delete(s:out)
  call term_sendkeys(s:term, ':call writefile([string(' . a:expr . ')], ' . string(s:out) . ")\<CR>")
  let l:start = reltime()
  let l:lines = []
  while empty(l:lines) && reltimefloat(reltime(l:start)) * 1000 < a:ms
    sleep 10m
    let l:lines = filereadable(s:out) ? readfile(s:out) : []
  endwhile
  return empty(l:lines) ? v:none : eval(l:lines[0])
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
" The row of the screen where pat is, as soon as it is there; 0 after 10 s.
function! s:row(pat) abort
  let l:start = reltime()
  while reltimefloat(reltime(l:start)) < 10
    let l:row = match(map(range(1, 30), 'term_getline(s:term, v:val)'), a:pat) + 1
    if l:row
      return l:row
    endif
    sleep 20m
  endwhile
  return 0
endfunction
" (Another column each time: a click at the place of the last ones would be the third
" of a triple click.)
let s:runs = 0
function! s:button(row, up) abort
  let l:col = stridx(term_getline(s:term, a:row), 'top_') + 2 + s:runs
  call term_sendkeys(s:term, "\<Esc>[<0;" . l:col . ';' . a:row . (a:up ? 'm' : 'M'))
endfunction

call TTrue(s:until('get(cavim#lsp#server(), "ready", 0) ? 1 : 0'), 'server ready')
call TTrue(s:until('cavim#lsp#wait_parsed(bufnr("%"))'), 'parsed')
let s:pid = s:ask('job_info(cavim#lsp#server().job).process', 5000)
call TTrue(s:pid > 1, 'the pid of the server')

for [s:nr, s:path] in [[2, 'top_b\.u_two'], [1, 'top_a\.u_one']]
  for s:command in ['CvDriver b', 'CvCone b']
    let s:name = s:command . ', row ' . s:nr . ': '
    let s:runs += 1
    " (the choice is remembered)
    call term_sendkeys(s:term, ":unlet! w:cavim_inst_path | lclose | " . s:command . "\<CR>")
    let s:at = s:row('\<' . s:nr . '\. ' . s:path)
    call TTrue(s:at, s:name . 'the menu')
    call s:button(s:at, 0)
    call s:button(s:at, 1)
    call TSignal('STOP', s:pid)
    call s:button(s:at, 0)
    call TTrue(s:row('waiting for the server'), s:name . 'waits for the server')
    call s:button(s:at, 1)
    call TSignal('CONT', s:pid)
    " (nothing typed before it is there: that would give up)
    call TTrue(s:row('top\.sv|\d\+'), s:name . 'its list is shown')
    call TMatch(s:ask('getloclist(0, {"title": 1}).title', 5000), s:path, s:name . 'for that instance')
  endfor
endfor

" Another special key gives up, and does what it does.
call term_sendkeys(s:term, "gg")
call TSignal('STOP', s:pid)
call term_sendkeys(s:term, ":CvDriver b\<CR>")
call TTrue(s:row('waiting for the server'), 'an arrow key: waits')
call term_sendkeys(s:term, "\<Down>")
call TEqual(s:ask('line(".")', 5000), 2, 'an arrow key gives up and moves')
call TSignal('CONT', s:pid)

" In a macro that is recorded it stands once: played, it would move twice.
call term_sendkeys(s:term, "ggqa")
call TSignal('STOP', s:pid)
call term_sendkeys(s:term, ":CvDriver b\<CR>")
call TTrue(s:row('waiting for the server'), 'a macro: waits')
call term_sendkeys(s:term, "\<Down>q")
call TEqual(s:ask('[line("."), count(getreg("a"), "\<Down>")]', 5000), [2, 1], 'an arrow key is recorded once')
call TSignal('CONT', s:pid)

call term_sendkeys(s:term, "\<Esc>:qa!\<CR>")
let s:start = reltime()
while term_getstatus(s:term) !~# 'finished' && reltimefloat(reltime(s:start)) < 10
  sleep 20m
endwhile
call TMatch(term_getstatus(s:term), 'finished', 'quits')
call TDone('test_select_click')
