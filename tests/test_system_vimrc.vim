" Bundled $VIM/vimrc and $VIM/gvimrc:
" the settings, ~/.vimrc overriding them, the gvim font choice, the font
" install/uninstall, and the [E:n W:n] status line part.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:bundle = g:cv_root . '/scripts/el7/bundle'
if !isdirectory(s:bundle)
  let s:bundle = fnamemodify(resolve(exepath('cavim-doctor')), ':h:h')
endif
" In the source tree they are system-vimrc / system-gvimrc; installed, $VIM/vimrc.
let s:vimrc = filereadable(s:bundle . '/system-vimrc') ? s:bundle . '/system-vimrc' : $VIM . '/vimrc'
let s:gvimrc = filereadable(s:bundle . '/system-gvimrc') ? s:bundle . '/system-gvimrc' : $VIM . '/gvimrc'
call TTrue(filereadable(s:vimrc) && filereadable(s:gvimrc), 'system vimrc and gvimrc found')
let s:vim = v:progpath

" Run a child Vim with HOME=home: source the files, then report expr.
function! s:child(home, sources, expr, ...) abort
  let l:env = a:0 ? a:1 : ''
  " 'compatible' on, as when Vim reads $VIM/vimrc at startup.
  let l:cmd = 'HOME=' . shellescape(a:home) . ' ' . l:env . ' ' . shellescape(s:vim) . ' -u NONE -i NONE -X -es -c "set compatible"'
  for l:s in a:sources
    let l:cmd .= ' -c ' . shellescape(l:s =~# '^:' ? l:s[1:] : 'source ' . fnameescape(l:s))
  endfor
  let l:out = tempname()
  let l:cmd .= ' -c ' . shellescape('call writefile([string(' . a:expr . ')], ' . string(l:out) . ')') . ' -c "qall!" </dev/null >/dev/null 2>&1'
  call system(l:cmd)
  return filereadable(l:out) ? eval(readfile(l:out)[0]) : 'no output'
endfunction

" A real start (no -u, no -N) with this file as $VIM/vimrc: no errors.
" Only where Vim reads "$VIM/vimrc" (the bundled build; Debian's reads /etc/vim/vimrc).
if execute('version') !~# 'system vimrc file: "\$VIM/vimrc"'
  call TNote('real start SKIPPED: this Vim does not read $VIM/vimrc')
else
let s:vimdir = tempname()
call mkdir(s:vimdir, 'p')
call writefile(readfile(s:vimrc), s:vimdir . '/vimrc')
let s:msgs = tempname()
call system('HOME=' . shellescape(tempname()) . ' VIM=' . shellescape(s:vimdir) . ' VIMRUNTIME=' . shellescape($VIMRUNTIME) . ' ' . shellescape(s:vim)
      \ . ' -X -i NONE --not-a-term -c ' . shellescape('call writefile([get(g:, "colors_name", ""), &number] + split(execute("messages"), "\n"), ' . string(s:msgs) . ')')
      \ . ' -c "qall!" </dev/null >/dev/null 2>&1')
let s:m = readfile(s:msgs)
call TEqual(s:m[0 : 1], ['retrobox', '1'], 'started as Vim starts: settings applied')
call TEqual(filter(s:m[2 :], 'v:val =~# "^E\\d\\+:\\|Error detected"'), [], 'started as Vim starts: no errors')
" The same with a ~/.vimrc: it switches 'compatible' off after this file ran.
" With the plugin's own scripts, which use continuation lines.
for [s:name, s:lines] in items({'empty': [], 'one line': ['set number'], 'continued': ['let g:cavim = {', "      \\ 'format_on_save': 0,", '      \ }'], 'nocompatible': ['set nocompatible']})
  let s:h = tempname()
  call mkdir(s:h, 'p')
  call writefile(s:lines, s:h . '/.vimrc')
  let s:msgs = tempname()
  call system('HOME=' . shellescape(s:h) . ' VIM=' . shellescape(s:vimdir) . ' VIMRUNTIME=' . shellescape($VIMRUNTIME) . ' ' . shellescape(s:vim)
        \ . ' -X -i NONE --not-a-term -c ' . shellescape('source ' . fnameescape(g:cv_root . '/autoload/cavim/ui.vim'))
        \ . ' -c ' . shellescape('call writefile([&cpo =~# "C", &compatible] + split(execute("messages"), "\n"), ' . string(s:msgs) . ')')
        \ . ' -c "qall!" </dev/null >/dev/null 2>&1')
  let s:m = filereadable(s:msgs) ? readfile(s:msgs) : ['no output']
  call TEqual(s:m[0 : 1], ['0', '0'], '~/.vimrc ' . s:name . ': continuation lines work')
  call TEqual(filter(s:m[2 :], 'v:val =~# "^E\\d\\+:\\|Error detected"'), [], '~/.vimrc ' . s:name . ': no errors')
endfor
endif

let s:home = tempname()
call mkdir(s:home, 'p')
let s:opts = s:child(s:home, [s:vimrc], '[&et, &ts, &sw, &sts, &nu, &scl, &fdc, &cul, &cc, &list, &lcs, &wrap,'
      \ . ' &udf, &udir, &fencs, &mouse, &is, &hls, &ic, &scs, &ls, &hidden, get(g:, "colors_name", ""), &bg,'
      \ . ' &stl =~# "cavim#ui#status_diag()", isdirectory(expand("~/.cache/cavim/undo"))]')
call TEqual(s:opts, [1, 4, 4, 4, 1, 'yes', 0, 1, '', 1, 'tab:» ,trail:·,nbsp:␣', 0,
      \ 1, s:home . '/.cache/cavim/undo//', 'ucs-bom,utf-8,gb18030,latin1', 'a', 1, 1, 1, 1, 2, 1, 'retrobox', 'dark',
      \ 1, 1], 'settings')

" ~/.vimrc comes after: its settings and colour scheme win.
let s:user = tempname()
call writefile(['set nonumber tabstop=8 signcolumn=auto', 'colorscheme habamax'], s:user)
call TEqual(s:child(s:home, [s:vimrc, s:user], '[&nu, &ts, &scl, g:colors_name]'), [0, 8, 'auto', 'habamax'], '~/.vimrc overrides')

" gvimrc: the font is the first family fontconfig lists exactly.
let s:bin = tempname()
call mkdir(s:bin, 'p')
function! s:fc_list(families) abort
  call writefile(['#!/bin/sh'] + map(copy(a:families), '"echo ''" . v:val . "''"'), s:bin . '/fc-list')
  call setfperm(s:bin . '/fc-list', 'rwxr-xr-x')
endfunction
let s:path = 'PATH=' . shellescape(s:bin . ':' . $PATH)
let s:gui = '[&guifont, &guifontwide, &go =~# "T", &go =~# "c", &lines, &columns]'
call s:fc_list(['DejaVu Sans Mono,DejaVu Sans Mono Book', 'JetBrains Mono,JetBrains Mono Light'])
call TEqual(s:child(s:home, [s:vimrc, ':set go=aegimrLtT', s:gvimrc], s:gui, s:path),
      \ ['JetBrains Mono 11', 'WenQuanYi Micro Hei Mono 11', 0, 1, 48, 150], 'gvim: JetBrains Mono 11, no toolbar, c, 48x150')
call s:fc_list(['JetBrains Mono NL,JetBrains Mono NL Light', 'DejaVu Sans Mono'])
call TEqual(s:child(s:home, [s:vimrc, s:gvimrc], '&guifont', s:path), 'DejaVu Sans Mono 11', 'only the NL variant: DejaVu Sans Mono')
call s:fc_list([])
call TEqual(s:child(s:home, [s:vimrc, s:gvimrc], '&guifont', s:path), 'DejaVu Sans Mono 11', 'fontconfig knows neither: the last one')
call writefile(['set guifont=Monospace\ 13', 'let g:cavim_gui.lines = 30'], s:user)
call TEqual(s:child(s:home, [s:vimrc, s:user, s:gvimrc], '[&guifont, &lines]', s:path), ['Monospace 13', 30], '~/.vimrc font and size kept')
call writefile(['let g:cavim_gui = {}'], s:user)
call TEqual(s:child(s:home, [s:vimrc, s:user, ':set go=aegimrLtT', s:gvimrc], '[&guifont, &go]', s:path), ['', 'aegimrLtT'],
      \ 'g:cavim_gui = {}: gvim defaults')
" The name before the rename: changed in place, or replaced.
call writefile(['let g:lazyverilog_gui.lines = 33'], s:user)
call TEqual(s:child(s:home, [s:vimrc, s:user, s:gvimrc], '&lines', s:path), 33, 'g:lazyverilog_gui changed in ~/.vimrc')
call writefile(['let g:lazyverilog_gui = {}'], s:user)
call TEqual(s:child(s:home, [s:vimrc, s:user, ':set go=aegimrLtT', s:gvimrc], '[&guifont, &go]', s:path), ['', 'aegimrLtT'],
      \ 'g:lazyverilog_gui = {}: gvim defaults')
call writefile(['let g:lazyverilog_gui = {}', 'let g:cavim_gui = {"lines": 34}'], s:user)
call TEqual(s:child(s:home, [s:vimrc, s:user, s:gvimrc], '&lines', s:path), 34, 'g:cavim_gui wins')
let s:oldhome = tempname()
call mkdir(s:oldhome . '/.cache/lazyverilog/undo', 'p')
call TEqual(s:child(s:oldhome, [s:vimrc], '&udir'),
      \ s:oldhome . '/.cache/cavim/undo//,' . s:oldhome . '/.cache/lazyverilog/undo//', 'undo history of the old name is still found')

" install.sh / uninstall.sh put the font in ~/.fonts/cavim and update the cache.
let s:src = tempname()
call mkdir(s:src . '/fonts', 'p')
call mkdir(s:src . '/bin', 'p')
call writefile(['bundle: cv-font-test'], s:src . '/VERSION')
call writefile(['ttf'], s:src . '/fonts/JetBrainsMono-Regular.ttf')
for s:f in ['install.sh', 'uninstall.sh']
  call writefile(readfile(s:bundle . '/' . s:f), s:src . '/' . s:f)
endfor
call writefile(['#!/bin/sh', 'echo "$*" >> ' . shellescape(s:bin . '/fc-cache.log')], s:bin . '/fc-cache')
call setfperm(s:bin . '/fc-cache', 'rwxr-xr-x')
let s:ihome = tempname()
call mkdir(s:ihome . '/.fonts', 'p')
call writefile(['mine'], s:ihome . '/.fonts/user.ttf')
let s:env = 'HOME=' . shellescape(s:ihome) . ' ' . s:path . ' '
" Links of a bundle from before the rename are taken over, foreign ones are not.
let s:oldb = s:ihome . '/.local/lazyverilog/lazyverilog-el7-20261221-ac0ac3e'
call mkdir(s:oldb . '/bin', 'p')
call mkdir(s:ihome . '/bin', 'p')
call writefile(['bundle: lazyverilog-el7-20261221-ac0ac3e'], s:oldb . '/VERSION')
call system('ln -s ' . shellescape(s:oldb) . ' ' . shellescape(s:ihome . '/.local/lazyverilog/current'))
call system('ln -s ' . shellescape(s:ihome . '/.local/lazyverilog/current/bin/cavim-doctor') . ' ' . shellescape(s:ihome . '/bin/cavim-doctor'))
call system('ln -s ' . shellescape(s:ihome . '/.local/lazyverilog/current/bin/lazyverilog-fmt') . ' ' . shellescape(s:ihome . '/bin/lazyverilog-fmt'))
call system('ln -s ' . shellescape(s:ihome . '/.local/lazyverilog/current/bin/lv-doctor') . ' ' . shellescape(s:ihome . '/bin/lv-doctor'))
call system('ln -s /usr/bin/true ' . shellescape(s:ihome . '/bin/caview'))
let s:out = system(s:env . 'sh ' . shellescape(s:src . '/install.sh') . ' --no-doctor --bindir ' . shellescape(s:ihome . '/bin'))
call TEqual(v:shell_error, 0, 'install.sh succeeds: ' . s:out)
call TMatch(s:out, 'still in [^\n]*/bin:\n\s*lv-doctor\n', 'install.sh names the old commands left')
call TEqual(readfile(s:ihome . '/.fonts/cavim/JetBrainsMono-Regular.ttf'), ['ttf'], 'font copied to ~/.fonts/cavim')
call TEqual(readfile(s:bin . '/fc-cache.log'), ['-f ' . s:ihome . '/.fonts'], 'fc-cache -f ~/.fonts')
" Every cv-* command the README tells users to run gets a link in --bindir
" (cavim-format-check was missing: only reachable by its full path).
for s:n in ['cavim', 'cavim-fmt', 'lazyverilog-fmt', 'cavim-doctor', 'cavim-selftest', 'cavim-format-check']
  call TEqual(trim(system('readlink ' . shellescape(s:ihome . '/bin/' . s:n))),
        \ s:ihome . '/.local/cavim/current/bin/' . s:n, 'install.sh links ' . s:n)
endfor
call TEqual(trim(system('readlink ' . shellescape(s:ihome . '/bin/caview'))), '/usr/bin/true', 'a foreign link is not touched')
let s:out = system(s:env . 'sh ' . shellescape(s:ihome . '/.local/cavim/cv-font-test/uninstall.sh'))
call TFalse(isdirectory(s:ihome . '/.fonts/cavim'), 'uninstall removes ~/.fonts/cavim: ' . s:out)
call TEqual(readfile(s:ihome . '/.fonts/user.ttf'), ['mine'], "the user's own fonts stay")
call TEqual(len(readfile(s:bin . '/fc-cache.log')), 2, 'cache updated again')

" A shared installation (--prefix) next to a personal one: each uninstall.sh
" removes the one it is part of.  Reached through a symbolic link, as /proj is.
let s:shared = tempname()
call mkdir(s:shared . '/real', 'p')
call system('ln -s real ' . shellescape(s:shared . '/proj'))
function! s:install(args) abort
  return system(s:env . 'sh ' . shellescape(s:src . '/install.sh') . ' --no-doctor ' . a:args)
endfunction
function! s:left() abort
  return [filereadable(s:ihome . '/.local/cavim/current/VERSION'), !empty(glob(s:ihome . '/bin/cavim', 1, 1, 1)),
        \ isdirectory(s:ihome . '/.fonts/cavim'), filereadable(s:shared . '/real/cavim/current/VERSION'), !empty(glob(s:shared . '/bin/*', 1, 1, 1))]
endfunction
call s:install('')
call s:install('--prefix ' . shellescape(s:shared . '/proj/cavim') . ' --bindir ' . shellescape(s:shared . '/bin'))
call TEqual(s:left(), [1, 1, 1, 1, 1], 'setup: both installed')
let s:out = system(s:env . 'sh ' . shellescape(s:shared . '/real/cavim/current/uninstall.sh'))
call TEqual(s:left(), [1, 1, 1, 0, 0], 'the shared one only: ' . s:out)
let s:out = system(s:env . 'sh ' . shellescape(s:src . '/uninstall.sh'))
call TEqual(s:left(), [0, 0, 0, 0, 0], 'from the unpacked bundle: the personal one: ' . s:out)

" What each launcher name runs (a fake vim / loader prints its arguments).
let s:run = tempname()
for s:d in ['bin', 'libexec', 'vim/bin', 'server/glibc']
  call mkdir(s:run . '/' . s:d, 'p')
endfor
for [s:f, s:text] in [['vim/bin/vim', 'echo "$*"'], ['server/glibc/ld-linux-x86-64.so.2', 'basename "$3"'], ['server/lazyverilog-fmt', '']]
  call writefile(['#!/bin/sh', s:text], s:run . '/' . s:f)
  call setfperm(s:run . '/' . s:f, 'rwxr-xr-x')
endfor
for s:f in ['vim-run', 'glibc-run', 'display-check']
  call writefile(readfile(s:bundle . '/libexec/' . s:f), s:run . '/libexec/' . s:f)
  call setfperm(s:run . '/libexec/' . s:f, 'rwxr-xr-x')
endfor
call system('ln -s ../libexec/vim-run ' . shellescape(s:run . '/bin/cavim'))
let s:cavim = shellescape(s:run . '/bin/cavim')
for [s:args, s:want] in items({'x': 'x', '-d x y': '-d x y', '-R x': '-R x'})
  call TEqual(trim(system('DISPLAY=:7 ' . s:cavim . ' ' . s:args)), '-g ' . s:want, 'cavim ' . s:args)
endfor
" Without a display: a message, no Vim; what only prints still works.
for s:args in ['', 'x', '-- --version']
  let s:out = system('DISPLAY= ' . s:cavim . ' ' . s:args)
  call TEqual([v:shell_error, s:out =~# '^cavim: cannot open a window, DISPLAY is not set'], [1, 1], 'no display: ' . s:out)
endfor
call writefile(['#!/bin/sh', 'case "$*" in *--remote-expr*) echo "No display: Send expression failed." >&2 ;; *) echo "$*" ;; esac'], s:run . '/vim/bin/vim')
let s:out = system('DISPLAY=:7 ' . s:cavim . ' x')
call TEqual([v:shell_error, s:out =~# '^cavim: cannot open a window, the display :7 does not answer\.\n'], [1, 1], 'a dead display: ' . s:out)
call TEqual(trim(system('DISPLAY=:7 ' . s:cavim . ' --version')), '-g --version', 'a dead display: --version')
" What the X library says stands first when the display refuses the user.
for s:x in ['Authorization required, but no authorization protocol specified', 'Invalid MIT-MAGIC-COOKIE-1 key']
  call writefile(['#!/bin/sh', 'case "$*" in *--remote-expr*) printf "' . s:x . '\n\nNo display: Send expression failed.\n" >&2 ;; *) echo "$*" ;; esac'], s:run . '/vim/bin/vim')
  let s:out = system('DISPLAY=:7 ' . s:cavim . ' x')
  call TEqual([v:shell_error, s:out =~# '^cavim: cannot open a window, the display :7 refuses this user (xauth)\.\n'], [1, 1], 'refused: ' . s:out)
endfor
" -display is the one that is asked, and a link with another name is cavim too.
call writefile(['#!/bin/sh', 'case "$DISPLAY,$*" in :8,*--remote-expr*) ;; *--remote-expr*) echo "No display" ;; *) echo "$*" ;; esac'], s:run . '/vim/bin/vim')
call TEqual(trim(system('DISPLAY= ' . s:cavim . ' -display :8 x')), '-g -display :8 x', '-display')
call system('ln -s bin/cavim ' . shellescape(s:run . '/cv'))
call TEqual(trim(system('DISPLAY=:8 ' . shellescape(s:run . '/cv') . ' x')), '-g x', 'another name')
call TMatch(system('DISPLAY=:7 ' . shellescape(s:run . '/cv') . ' x'), 'the display :7 does not answer', 'another name, dead display')
call TMatch(system('DISPLAY= ' . s:cavim . ' --version'), ' --version\n$', 'no display: --version')
" What is started from cavim (:!git commit) finds the bundled Vim, not the
" system's, which cannot use its runtime files.
call writefile(['#!/bin/sh', 'command -v vim', 'command -v cavim'], s:run . '/vim/bin/vim')
call mkdir(s:run . '/libexec/inside')
for s:n in ['vim', 'gvim', 'vimdiff', 'gvimdiff', 'view']
  call system('ln -s ../vim-run ' . shellescape(s:run . '/libexec/inside/' . s:n))
endfor
call TEqual(split(system('DISPLAY=:7 ' . s:cavim), "\n"), [s:run . '/libexec/inside/vim', s:run . '/bin/cavim'], 'PATH inside cavim')
call writefile(['#!/bin/sh', 'echo "$*"'], s:run . '/vim/bin/vim')
for [s:n, s:want] in items({'vim': 'x', 'gvim': '-g x', 'vimdiff': '-d x', 'gvimdiff': '-g -d x', 'view': '-R x'})
  call TEqual(trim(system(shellescape(s:run . '/libexec/inside/' . s:n) . ' x')), s:want, 'inside: ' . s:n)
endfor
if filereadable(g:cv_root . '/scripts/el7/make-bundle.sh')
  let s:make = readfile(g:cv_root . '/scripts/el7/make-bundle.sh')
  call TEqual(len(filter(copy(s:make), 'v:val =~# ''vim-run "$B/bin/''')), 1, 'make-bundle.sh: one name in bin/')
  call TEqual(len(filter(copy(s:make), 'v:val =~# ''^for n in vim gvim vimdiff gvimdiff view; do ln -s \.\./vim-run "$B/libexec/inside/$n"''')), 1, 'make-bundle.sh: the names inside')
endif
for s:n in ['cavim-fmt', 'lazyverilog-fmt']
  call system('ln -s ../libexec/glibc-run ' . shellescape(s:run . '/bin/' . s:n))
  call TEqual(trim(system(shellescape(s:run . '/bin/' . s:n))), 'lazyverilog-fmt', s:n . ' runs the formatter')
endfor

" [E:n W:n] in the status line for the current buffer.
" An undeclared identifier in a copy of a fixture project with background
" compilation (scratch, not testdata).
let s:dir = TCopyFixture('quickfix')
call writefile(['module m_err(input logic a, output logic b);', 'assign b = nope;', 'endmodule'], s:dir . '/m_err.sv')
execute 'edit' fnameescape(s:dir . '/m_err.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:waited = 0
while cavim#ui#status_diag() ==# '' && s:waited < 15000
  sleep 200m
  let s:waited += 200
endwhile
let s:c = lsp#lsp#ErrorCount()
call TTrue(s:c.Error > 0, 'the undeclared identifier is an error')
call TEqual(cavim#ui#status_diag(), ' [' . join(['E:' . s:c.Error] + (s:c.Warn ? ['W:' . s:c.Warn] : [])) . ']', 'status line shows the counts: ' . string(s:c))
enew
call TEqual(cavim#ui#status_diag(), '', 'nothing for a buffer without diagnostics')

" ---- 'ignorecase' is for searching: :s and :g look at the case ---------------------
let s:home = tempname()
call mkdir(s:home, 'p')
function! s:edit(keys) abort
  return s:child(s:home, [s:vimrc, ':call setline(1, ["REQ U_REQ (.req_a (req_a));", "x"])', ':call feedkeys("' . escape(a:keys, '"') . ':let g:ic = &ignorecase\<CR>", "xt")'],
        \ '[getline(1), g:ic]')
endfunction
call TEqual(s:edit(":1s/req_/snp_/g\\<CR>"), ['REQ U_REQ (.snp_a (snp_a));', 1], ':s leaves the name in capitals')
call TEqual(s:edit(":%s/req/x/g | s/U_REQ/U_X/\\<CR>"), ['REQ U_X (.x_a (x_a));', 1], 'one after the other')
call TEqual(s:edit(":1,2s,req_,snp_,g\\<CR>:1,$s#req\\\\c#n#g\\<CR>"), ['n U_n (.snp_a (snp_a));', 1], '\c ignores it')
call TEqual(s:edit(":g/u_req/d\\<CR>"), ['REQ U_REQ (.req_a (req_a));', 1], ':g')
call TEqual(s:edit("$/u_req\\<CR>x"), ['REQ _REQ (.req_a (req_a));', 1], 'a search ignores it as before')
call TEqual(s:edit(":set noic\\<CR>:s/req_/a_/\\<CR>")[1], 0, "the user's own setting stays")

call TDone('test_system_vimrc')
