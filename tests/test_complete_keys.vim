" The keys of the completion menu, in a real terminal
" (tests/drive_complete_keys.vim): <CR> takes the chosen entry, and is a line
" break when none is chosen; <C-e> closes the menu until more is typed.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('inst')
call mkdir(s:dir . '/sub')
call writefile([], s:dir . '/sub/deep.svh')
let s:inst = ['FIFO U_FIFO(', '  .i_clk(i_clk),', '  .i_rst_n(i_rst_n),', '  .i_data(i_data),', '  .o_data(o_data)', ');']
" [what, steps, what the steps meet, the lines below the declaration]
let s:cases = [
      \ ['<Down> <CR>: the instance', [['oFI', 'menu'], ['\<Down>\<CR>', 'inst']], ['menu', 'inst'], s:inst],
      \ ['<C-n> <CR>: the instance', [['oFI', 'menu'], ['\<C-n>\<CR>', 'inst']], ['menu', 'inst'], s:inst],
      \ ['<C-n> <C-y>: as before', [['oFI', 'menu'], ['\<C-n>\<C-y>', 'inst']], ['menu', 'inst'], s:inst],
      \ ['none chosen, <CR>: a line break', [['oFI', 'menu'], ['\<CR>x', 'shut']], ['menu', 'shut'], ['FI', 'x']],
      \ ['<C-e>: closed, open again with the next character', [['oFI', 'menu'], ['\<C-e>', 'shut'], ['F', 'menu']],
      \   ['menu', 'shut', 'menu'], ['FIF']],
      \ ['<C-n> <C-e>: what was typed', [['oFI', 'menu'], ['\<C-n>\<C-e>', 'shut']], ['menu', 'shut'], ['FI']],
      \ ['<C-Space> in the open menu, <CR>: the instance', [['oFI', 'menu'], ['\<C-@>\<CR>', 'inst']], ['menu', 'inst'], s:inst],
      \ ['<C-Space> before the menu is open, <CR>: the instance', [['oFI\<C-@>', 'space'], ['\<CR>', 'inst']], ['space', 'inst'], s:inst],
      \ ['<C-n>, then backspace over all of it', [['oFI', 'menu'], ['\<C-n>\<BS>\<BS>\<BS>\<BS>', 'shut']], ['menu', 'shut'], ['']],
      \ ]
" The files of an `include: at the quote, and again behind a directory.
let s:cases += [['`include: the files at every level',
      \ [['o`include \"', 'has sub/'], ['s\<Down>\<CR>', 'has deep.svh"'], ['\<Down>\<CR>', 'shut']], ['has sub/', 'has deep.svh"', 'shut'], ['`include "sub/deep.svh"']]]
" With auto_complete = 0 the menu opens when it is asked for, its first entry chosen.
let s:asked_cases = [
      \ ['typing opens no menu', [['oFI', 'shut'], ['F', 'shut']], ['shut', 'shut'], ['FIF']],
      \ ['<C-x><C-o> <CR>: the instance', [['oFI\<C-x>\<C-o>', 'asked'], ['\<CR>', 'inst']], ['asked', 'inst'], s:inst],
      \ ['<C-Space> <CR>: the instance', [['oFI\<C-@>', 'space'], ['\<CR>', 'inst']], ['space', 'inst'], s:inst],
      \ ['<C-x><C-o>, then backspace', [['oFI\<C-x>\<C-o>', 'asked'], ['\<BS>\<BS>x', 'shut']], ['asked', 'shut'], ['x']],
      \ ['<C-x><C-o> <C-e>: closed', [['oFI\<C-x>\<C-o>', 'asked'], ['\<C-e>', 'shut'], ['F', 'shut']], ['asked', 'shut', 'shut'], ['FIF']],
      \ ]
let $CV_DRIVE_FILE = s:dir . '/top.sv'
" As test_extras_snippet does: a FIFO that never ends as stdin, sh syntax.
set shell=/bin/sh shellcmdflag=-c shellredir=>%s\ 2>&1 shellquote= shellxquote=
function! s:drive(cases, auto) abort
  let $CV_DRIVE_CASES = json_encode(map(copy(a:cases), 'v:val[1]'))
  let $CV_DRIVE_OUT = s:dir . '/out' . a:auto
  let l:fifo = tempname()
  call system('mkfifo ' . shellescape(l:fifo))
  call system(printf('TERM=xterm timeout 100 script -qec %s /dev/null <>%s >/dev/null 2>&1',
        \ shellescape(printf('%s%s -Nu %s -i NONE -S %s', v:progpath,
        \ a:auto ? '' : ' --cmd "let g:cv_test_cfg = {''auto_complete'': 0}"',
        \ g:cv_root . '/tests/minimal.vim', g:cv_root . '/tests/drive_complete_keys.vim')),
        \ shellescape(l:fifo)))
  let l:lines = filereadable($CV_DRIVE_OUT) ? readfile($CV_DRIVE_OUT) : []
  for l:i in range(len(a:cases))
    let l:got = get(l:lines, l:i, '') =~# '^{' ? json_decode(l:lines[l:i]) : {'seen': ['no output from the driver'], 'text': []}
    call TEqual(l:got.seen, a:cases[l:i][2] + ['normal'], a:cases[l:i][0])
    call TEqual(l:got.text, a:cases[l:i][3] + ['', 'endmodule'], a:cases[l:i][0] . ': text')
  endfor
endfunction
call s:drive(s:cases, 1)
call s:drive(s:asked_cases, 0)

" Without a menu they are the plain keys, and a <C-e> of the user's own stays.
execute 'edit' fnameescape(s:dir . '/top.sv')
call TEqual([cavim#complete#enter(), cavim#complete#close()], ["\<CR>", "\<C-e>"], 'no menu: plain keys')
call TMatch(maparg('<C-e>', 'i'), 'cavim#complete#close', '<C-e> is mapped')
bwipeout!
inoremap <C-e> <End>
execute 'edit' fnameescape(s:dir . '/top.sv')
call TEqual(maparg('<C-e>', 'i'), '<End>', 'the user''s <C-e> is left')
call TDone('test_complete_keys')
