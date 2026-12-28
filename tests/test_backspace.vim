" The Backspace key with the completion menu open, in a real terminal
" (tests/drive_backspace.vim): it deletes when the terminal sends ^? but has ^H
" as its erase character, and with a 'backspace' that lacks "start".
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:typed = ['oFIF', "\x7f", 'FI']
let s:all = ['oFIF', "\x7f\x7f\x7f", '']
let s:real_ctrl_h = ['oFIF', "\x08", 'FI']
let s:chosen = ['oFI', "\x0e\x7f\x7f\x7f", 'F']
let s:earlier = ['oFI\<Esc>aF', "\x7f\x7f", 'F']
let s:delete = ['oFIFx\<Left>', "\<Esc>[3~", 'FIF']
" [what, TERM, stty erase, vimrc lines, cases, the last line: :CvInfo]
let s:runs = [
      \ ['erase ^H, Vim has <Del> = ^?', 'xterm-256color', '^H', '', [s:typed, s:all, s:real_ctrl_h, s:chosen, s:earlier],
      \   '^<BS> = ^H, <Del> = ^\[\[3;\*\~, ^? is <BS> too, backspace=indent,eol,start$'],
      \ ['erase ^H, Vim has no key for ^?', 'xterm', '^H', '', [s:typed, s:all, s:real_ctrl_h], '<Del> = [^,]*, ^? is <BS> too'],
      \ ['erase ^?: nothing to do', 'xterm', '^?', '', [s:typed, s:all, s:real_ctrl_h, s:earlier], '<Del> = [^,]*, ^? as the terminal says'],
      \ ['set backspace=1', 'xterm', '^?', 'set backspace=1', [s:typed, s:earlier], 'backspace=indent,eol,start$'],
      \ ['the user''s <BS> still runs', 'xterm-256color', '^H', 'inoremap <BS> <BS>y', [['oFIF', "\x7f", 'FIy']], '<BS> is mapped: <BS>y$'],
      \ ]
" As test_extras_snippet does: a FIFO that never ends as stdin, sh syntax.
set shell=/bin/sh shellcmdflag=-c shellredir=>%s\ 2>&1 shellquote= shellxquote=
let s:cmds = []
for s:i in range(len(s:runs))
  let [s:what, s:term, s:erase, s:rc, s:cases, s:info] = s:runs[s:i]
  let s:dir = TCopyFixture('inst')
  let s:runs[s:i] += [s:dir . '/out']
  call writefile(['let g:cv_test_cfg = {"auto_complete": 1}', 'source ' . fnameescape(g:cv_root . '/tests/minimal.vim'), s:rc], s:dir . '/rc.vim')
  call system('mkfifo ' . shellescape(s:dir . '/keys'))
  call add(s:cmds, printf('CV_DRIVE_FILE=%s CV_DRIVE_OUT=%s CV_DRIVE_FIFO=%s CV_DRIVE_CASES=%s TERM=%s timeout 80 script -qec %s /dev/null <>%s >/dev/null 2>&1 &',
        \ shellescape(s:dir . '/top.sv'), shellescape(s:dir . '/out'), shellescape(s:dir . '/keys'), shellescape(json_encode(s:cases)), s:term,
        \ shellescape(printf('stty erase %s; exec %s -Nu %s -i NONE -S %s', shellescape(s:erase), v:progpath, s:dir . '/rc.vim', g:cv_root . '/tests/drive_backspace.vim')),
        \ shellescape(s:dir . '/keys')))
endfor
call system(join(s:cmds, "\n") . "\nwait")
for [s:what, s:term, s:erase, s:rc, s:cases, s:info, s:out] in s:runs
  let s:lines = filereadable(s:out) ? readfile(s:out) : ['no output from the driver']
  call TEqual(s:lines[:-2], map(copy(s:cases), 'v:val[2]'), s:what)
  call TMatch(s:lines[-1], s:info, s:what . ': :CvInfo')
endfor

" Off: the option is left as the user has it.
call cavim#config_set({'backspace_key': 0})
set backspace=1
execute 'edit' fnameescape(TCopyFixture('inst') . '/top.sv')
call TEqual(&backspace, '1', 'backspace_key = 0: left alone')
CvInfo
call TMatch(join(getbufline(cavim#ui#find_buffer('CavimPreview'), 1, '$'), "\n"), 'backspace  : .*backspace=1', ':CvInfo has the line')
call TDone('test_backspace')
