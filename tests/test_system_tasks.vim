" Completion of $dis..., of a bare $, and after `ifdef, in a real terminal
" (tests/drive_system_tasks.vim): the menu opens by itself, and what it gives is
" in the text once, with its $ and without a second backtick.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('system_tasks')
" [below which line, what is typed, what it becomes]
let s:cases = [
      \ ['posedge clk', '$disp', '^\$display$'],
      \ ['localparam', 'localparam int N = $clo', '^localparam int N = \$clog2$'],
      \ ['posedge clk', 'if ($test$pl', '^if (\$test\$plusargs$'],
      \ ['posedge clk', '$', '^\$\a\w*$'],
      \ ['localparam', '`ifdef WITH', '^`ifdef WITH_TRACE$'],
      \ ['localparam', '`ifdef TRA', '^`ifdef TRACE$'],
      \ ['localparam', 'logic [`WITH', '^logic \[`WITH_TRACE$'],
      \ ]
let $CV_DRIVE_FILE = s:dir . '/top.sv'
let $CV_DRIVE_CASES = json_encode(map(copy(s:cases), 'v:val[0:1]'))
let $CV_DRIVE_OUT = s:dir . '/out'
" As test_extras_snippet does: a FIFO that never ends as stdin, sh syntax.
set shell=/bin/sh shellcmdflag=-c shellredir=>%s\ 2>&1 shellquote= shellxquote=
let s:fifo = tempname()
call system('mkfifo ' . shellescape(s:fifo))
call system(printf('TERM=xterm timeout 100 script -qec %s /dev/null <>%s >/dev/null 2>&1',
      \ shellescape(printf('%s --cmd "let g:cv_test_cfg = {''auto_complete'': 1}" -Nu %s -i NONE -S %s', v:progpath,
      \ g:cv_root . '/tests/minimal.vim', g:cv_root . '/tests/drive_system_tasks.vim')),
      \ shellescape(s:fifo)))
let s:lines = filereadable($CV_DRIVE_OUT) ? readfile($CV_DRIVE_OUT) : []
for s:i in range(len(s:cases))
  call TMatch(get(s:lines, s:i, 'no output from the driver'), s:cases[s:i][2], s:cases[s:i][1])
endfor

call TDone('test_system_tasks')
