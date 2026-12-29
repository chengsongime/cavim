" install.sh puts the commands into PATH: a marked block in the start files of
" bash and csh/tcsh, replaced by the next install, removed by uninstall.sh.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:bundle = g:cv_root . '/scripts/el7/bundle'
if !isdirectory(s:bundle)
  let s:bundle = fnamemodify(resolve(exepath('cavim-doctor')), ':h:h')
endif
let s:src = tempname()
call mkdir(s:src . '/bin', 'p')
call writefile(['bundle: cv-path-test'], s:src . '/VERSION')
for s:f in ['install.sh', 'uninstall.sh']
  call writefile(readfile(s:bundle . '/' . s:f), s:src . '/' . s:f)
endfor
for s:f in ['cavim']
  call writefile(['#!/bin/sh', 'echo bundled'], s:src . '/bin/' . s:f)
  call setfperm(s:src . '/bin/' . s:f, 'rwxr-xr-x')
endfor
call mkdir(s:src . '/vim/plugin/docs', 'p')
call writefile(['# first'], s:src . '/vim/plugin/docs/QUICKSTART.md')
call system('ln -s vim/plugin/docs ' . shellescape(s:src . '/docs'))
let s:home = tempname()
call mkdir(s:home . '/dot', 'p')
let s:path = '/usr/bin:/bin'
function! s:sh(cmd, ...) abort
  return system('cd ' . shellescape(s:home) . ' && env -u BASH_ENV HOME=' . shellescape(s:home) . ' PATH=' . s:path
        \ . ' SHELL=' . (a:0 ? a:1 : '/bin/bash') . ' ' . a:cmd)
endfunction
function! s:install(args, ...) abort
  return s:sh('sh ' . shellescape(s:src . '/install.sh') . ' --no-doctor ' . a:args, a:0 ? a:1 : '/bin/bash')
endfunction
function! s:uninstall() abort
  return s:sh('sh .local/cavim/current/uninstall.sh')
endfunction
function! s:lines(file) abort
  return filereadable(s:home . '/' . a:file) ? readfile(s:home . '/' . a:file) : ['(none)']
endfunction
let s:csh = filter(['tcsh', 'csh', 'bsd-csh'], 'executable(v:val)')
" What each shell finds, and its PATH after the file was read twice.
function! s:finds(name) abort
  let l:out = {'bash': split(s:sh("bash -c '. ~/.bashrc; . ~/.bashrc; type -p " . a:name . "; echo $PATH'"), "\n")}
  for l:sh in s:csh
    let l:out[l:sh] = split(s:sh(exepath(l:sh) . " -c 'which " . a:name . "; " . exepath(l:sh) . " -c \"echo \\$PATH\"'"), "\n")
  endfor
  return l:out
endfunction
function! s:all_find(name, path, label) abort
  for [l:sh, l:got] in items(s:finds(a:name))
    call TEqual(l:got, [s:home . '/bin/' . a:name, a:path], a:label . ', ' . l:sh)
  endfor
endfunction
if empty(s:csh)
  call TNote('csh SKIPPED (no csh)')
endif

" ---- files that are there: added to, nothing else changes ----
call writefile(['export A=1', '# last'], s:home . '/.bashrc')
call writefile(['setenv A 1', 'alias a b'], s:home . '/dot/cshrc', 'b')   " no newline at the end
call system('ln -s dot/cshrc ' . shellescape(s:home . '/.cshrc'))
let s:out = s:install('')
call TEqual(v:shell_error, 0, 'install.sh: ' . s:out)
call TMatch(s:out, 'New terminals find the commands.*source \~/.bashrc.*source \~/.cshrc; rehash', 'says what to do now')
let s:guide = s:home . '/.local/cavim/current/docs/QUICKSTART.md'
call TEqual(split(s:out, "\n")[-1], 'First steps: ' . s:guide, 'the last line names the guide')
call TEqual(readfile(s:guide), ['# first'], 'and it is there')
call TEqual(filter(readfile(s:bundle . '/README.txt'), 'v:val =~# "插件目录 docs/"'), [], 'README.txt gives whole paths')
if filereadable(g:cv_root . '/scripts/el7/make-bundle.sh')
  " The link of the bundle leads to the docs of the plugin that is put there.
  let s:make = readfile(g:cv_root . '/scripts/el7/make-bundle.sh')
  let s:to = matchstr(join(s:make, "\n"), 'ln -s \zs\S\+\ze "$B/docs"')
  let s:vf = matchstr(join(s:make, "\n"), '\nVF="$B/\zs[^"]\+')
  call TEqual(s:to, s:vf . '/start/cavim/docs', 'make-bundle.sh: docs at the top')
else
  call TTrue(filereadable(s:bundle . '/docs/QUICKSTART.md'), 'docs at the top of the bundle')
endif
call TEqual(s:lines('.bashrc')[:1], ['export A=1', '# last'], '.bashrc: the old lines first')
call TEqual(s:lines('.cshrc')[:1], ['setenv A 1', 'alias a b'], '.cshrc: the old lines first, the last one whole')
call TEqual(getftype(s:home . '/.cshrc'), 'link', '.cshrc is still a link')
call TEqual(filter(readdir(s:home, 1), 'v:val =~# "old\\|tcshrc"'), [], 'no other file made')
call s:all_find('cavim', s:home . '/bin:/usr/bin:/bin', 'commands found, once in PATH')
" One entry: nothing else that starts an editor.
call TEqual(filter(readdir(s:home . '/bin'), 'v:val =~# "vim\\|view"'), ['cavim'] + filter(readdir(s:home . '/bin'), 'v:val =~# "^cavim-"'), 'only cavim starts Vim')

" ---- again: one block ----
let s:before = [s:lines('.bashrc'), s:lines('.cshrc')]
call s:install('')
call TEqual([s:lines('.bashrc'), s:lines('.cshrc')], s:before, 'a second install changes nothing')

" ---- what can be deleted: the unpacked directory, earlier versions with their size ----
call mkdir(s:home . '/.local/cavim/cavim-el7-20200101-abc', 'p')
call mkdir(s:home . '/.local/cavim/cavim-el7-notes', 'p')
call writefile(['bundle: cavim-el7-20200101-abc'], s:home . '/.local/cavim/cavim-el7-20200101-abc/VERSION')
let s:out = s:install('')
call TMatch(s:out, '\nNot needed any more: ' . escape(resolve(s:src), '.~') . '\n', 'the unpacked directory is not needed')
call TMatch(s:out, '\nEarlier versions[^\n]*\n  \d\+ MB  [^\n]*/\.local/cavim/cavim-el7-20200101-abc\nInstalled ', 'an earlier version, and nothing else')
call TTrue(isdirectory(s:home . '/.local/cavim/cavim-el7-20200101-abc'), 'it is only named')

" ---- ~/bin at the end of PATH ----
let s:path = '/usr/bin:/bin:' . s:home . '/bin'
call s:all_find('cavim', s:path, 'in PATH already: left as it is')

" ---- the other names of the versions before: ours go, others stay ----
let s:bin = s:home . '/bin/'
let s:cur = s:home . '/.local/cavim/current/bin/'
call system('ln -s .local ' . shellescape(s:home . '/viahere'))
for [s:n, s:to] in items({'gcavim': s:cur . 'gcavim', 'cavimdiff': s:cur . 'cavimdiff', 'gvim': s:home . '/viahere/cavim/current/bin/gvim',
      \ 'vim': '/opt/other/cavim/current/bin/vim', 'view': '/usr/bin/true', 'gcavimdiff': s:cur . 'cavim'})
  call system('ln -s ' . shellescape(s:to) . ' ' . shellescape(s:bin . s:n))
endfor
call writefile(['mine'], s:bin . 'caview')
let s:out = s:install('--as-default')
call TEqual(v:shell_error, 0, 'the old option is no error: ' . s:out)
call TMatch(s:out, '--as-default is gone', 'and it says so')
call TMatch(s:out, 'removed, use cavim instead: gcavim cavimdiff gvim\n', 'the names that went')
call TEqual(filter(['gcavim', 'cavimdiff', 'gvim', 'vim', 'view', 'gcavimdiff', 'caview'], 'getftype(s:bin . v:val) !=# ""'),
      \ ['vim', 'view', 'gcavimdiff', 'caview'], 'links of others and files stay')
call TEqual(count(join(s:lines('.cshrc'), "\n"), '>>> Cavim PATH'), 1, 'one block')
call TFalse(s:install('') =~# 'removed, use', 'nothing to remove the next time')
" Also in the bindir of an installation before (names in installed-links).
call mkdir(s:home . '/tools')
call system('ln -s ' . shellescape(s:cur . 'gcavim') . ' ' . shellescape(s:home . '/tools/gcavim'))
call writefile([s:home . '/tools/gcavim'], s:home . '/.local/cavim/installed-links', 'a')
call TMatch(s:install(''), 'removed, use cavim instead: gcavim\n', 'another bindir')
call TEqual(getftype(s:home . '/tools/gcavim'), '', 'and it is gone')
for s:n in ['vim', 'view', 'gcavimdiff', 'caview']
  call delete(s:bin . s:n)
endfor

" ---- tcsh reads ~/.tcshrc instead ----
call writefile(['# mine'], s:home . '/.tcshrc')
call s:install('')
call TEqual(count(join(s:lines('.tcshrc'), "\n"), '>>> Cavim PATH'), 1, '.tcshrc too')

" ---- uninstall: as before ----
let s:out = s:uninstall()
call TEqual([s:lines('.bashrc'), s:lines('.cshrc'), s:lines('.tcshrc')],
      \ [['export A=1', '# last'], ['setenv A 1', 'alias a b'], ['# mine']], 'uninstall takes only the block: ' . s:out)
call TEqual(getftype(s:home . '/.cshrc'), 'link', '.cshrc is still a link')

" ---- marks that are not in pairs: the user's lines may be between them ----
call s:install('')
let s:block = s:lines('.bashrc')[2:]
call TEqual([s:block[0][:15], s:block[-1][:15]], ['# >>> Cavim PATH', '# <<< Cavim PATH'], 'setup: the block')
let s:broken = {'no end': s:block[:-2] + ['export MINE=1'],
      \ 'two starts': [s:block[0], 'export MINE=1'] + s:block,
      \ 'end first': [s:block[-1], 'export MINE=1'] + s:block,
      \ 'no start': s:block[1:] + ['export MINE=1']}
for [s:what, s:text] in items(s:broken)
  call writefile(s:text, s:home . '/.bashrc')
  let s:out = s:install('')
  call TEqual(v:shell_error, 0, s:what . ': installed all the same')
  call TEqual(s:lines('.bashrc'), s:text, s:what . ', install: the file is left alone')
  call TMatch(s:out, 'skip [^\n]*/.bashrc: the lines [^\n]*Cavim PATH.*by hand', s:what . ', install: said so')
  let s:out = s:uninstall()
  call TEqual(s:lines('.bashrc'), s:text, s:what . ', uninstall: the file is left alone')
  if s:what !=# 'no start'
    call TMatch(s:out, 'skip [^\n]*/.bashrc: the lines [^\n]*Cavim PATH.*by hand', s:what . ', uninstall: said so')
  endif
endfor
" Two whole blocks: both go, the lines between them stay.
call writefile(s:block + ['export MINE=1'] + s:block, s:home . '/.bashrc')
call s:install('')
call TEqual(s:lines('.bashrc'), ['export MINE=1'] + s:block, 'two blocks: one left, the line between them too')
call s:uninstall()
call TEqual(s:lines('.bashrc'), ['export MINE=1'], 'uninstall: the line stays')
call TEqual(filter(readdir(s:home, 1), 'v:val =~# "cavim-old"'), [], 'no copy left behind')

" ---- no file yet: the one of the login shell; --no-path: none ----
for s:f in ['.bashrc', '.cshrc', '.tcshrc']
  call delete(s:home . '/' . s:f)
endfor
let s:path = '/usr/bin:/bin'
call TMatch(s:install('--no-path'), 'is not in PATH.  Add it:', '--no-path: the note')
call TEqual([s:lines('.bashrc'), s:lines('.cshrc')], [['(none)'], ['(none)']], '--no-path: no file')
call s:install('', '/bin/tcsh')
call TEqual([s:lines('.bashrc'), len(s:lines('.cshrc')) > 3], [['(none)'], 1], 'login shell tcsh: ~/.cshrc')
call delete(s:home . '/.cshrc')
call s:install('', '/bin/bash')
call TEqual([len(s:lines('.bashrc')) > 3, s:lines('.cshrc')], [1, ['(none)']], 'login shell bash: ~/.bashrc')

" ---- a file that cannot be written ----
if system('id -u') + 0 != 0
  call writefile(['# theirs'], s:home . '/.cshrc')
  call setfperm(s:home . '/.cshrc', 'r--r--r--')
  let s:out = s:install('')
  call TEqual(v:shell_error, 0, 'read-only .cshrc: installed all the same')
  call TMatch(s:out, 'skip [^\n]*/.cshrc (cannot be written)', 'read-only .cshrc: said so')
  call TEqual(s:lines('.cshrc'), ['# theirs'], 'read-only .cshrc: unchanged')
endif
call TDone('test_install_path')
