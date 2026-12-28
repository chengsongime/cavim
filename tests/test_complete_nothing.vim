" <C-Space> on a name that nothing starts with: Vim says that nothing was found, and a <C-e> after it
" takes nothing of the text away.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = tempname()
call mkdir(s:dir)

function! s:drive(name, lines, steps) abort
  let l:file = s:dir . '/' . a:name
  if !empty(a:lines)
    call writefile(a:lines, l:file)
  endif
  let l:plan = {'file': l:file, 'steps': a:steps, 'out': l:file . '.out'}
  call writefile([json_encode(l:plan)], l:file . '.plan')
  let $CV_DRIVE_PLAN = l:file . '.plan'
  " (See test_extras_snippet: a FIFO for script(1), sh for the command.)
  let l:saved = [&shell, &shellcmdflag, &shellredir, &shellquote, &shellxquote]
  set shell=/bin/sh shellcmdflag=-c shellredir=>%s\ 2>&1 shellquote= shellxquote=
  try
    let l:fifo = tempname()
    call system('mkfifo ' . shellescape(l:fifo))
    call system(printf('TERM=xterm timeout 70 script -qec %s /dev/null <>%s >/dev/null 2>&1',
          \ shellescape(printf('%s -Nu %s -i NONE -S %s', v:progpath,
          \ g:cv_root . '/tests/minimal.vim', g:cv_root . '/tests/drive_typing.vim')), shellescape(l:fifo)))
  finally
    let [&shell, &shellcmdflag, &shellredir, &shellquote, &shellxquote] = l:saved
  endtry
  return filereadable(l:plan.out) ? json_decode(readfile(l:plan.out)[0]) : {'seen': ['no output'], 'text': []}
endfunction

let s:row = 'join(map(range(1, 60), "screenstring(&lines, v:val)"), "")'
let s:r = s:drive('m.sv', ['module M (input logic clk);', '    logic busy;', '', 'endmodule'], [
      \ ['', ":language messages C\<CR>:set shortmess-=c\<CR>3Gccassign bus"],
      \ ['getline(3) =~# "bus$"', '\<C-@>'],
      \ ['pumvisible() || getline(3) =~# "busy$"', "\<C-e>y = zz_"],
      \ ['getline(3) =~# "y = zz_$"', '\<C-@>'],
      \ [s:row . ' =~# "Pattern not found"', '=' . s:row],
      \ ['', "\<C-e>"],
      \ ['', '=getline(3)'],
      \ ['', '\<BS>\<BS>\<BS>\<C-@>'],
      \ ['pumvisible()', '=getline(3) . "|" . join(map(complete_info(["items"]).items, "v:val.word"), ",")'],
      \ ['', "\<C-e>"],
      \ ['!pumvisible()', 'bus\<C-@>'],
      \ ['pumvisible() || getline(3) =~# "= busy$"', "\<C-e>\<Esc>"],
      \ ['mode() ==# "n"', '=getline(3)']])
call TMatch(get(s:r.seen, 0, ''), 'Pattern not found', 'Vim says so')
call TMatch(get(s:r.seen, 1, ''), 'assign busy = zz_', '<C-e> takes no text away')
call TMatch(get(s:r.seen, 2, ''), '^\s*assign busy = |.*\<clk\>', 'with nothing typed yet: the names of the module, its ports too')
call TMatch(get(s:r.seen, 3, ''), 'assign busy = bus', 'the next question is answered')
call TDone('test_complete_nothing')
