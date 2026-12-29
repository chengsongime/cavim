" A start without a file names :cv and the help, in one line without a key to press;
" :help cavim opens; the Lsp menu of gvim has no entry
" that can only fail.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:dir = TCopyFixture('ftplugin_width')
execute 'cd' fnameescape(s:dir)

" --- the start ---------------------------------------------------------------------
function! s:start(...) abort
  let s:term = term_start([v:progpath, '-Nu', g:cv_root . '/tests/minimal.vim', '-i', 'NONE', '-n'] + a:000,
        \ {'term_rows': 30, 'term_cols': 80, 'cwd': s:dir, 'env': {'LANGUAGE': 'en', 'TERM': 'xterm-256color'}})
endfunction
function! s:screen() abort
  return join(map(range(1, 30), 'term_getline(s:term, v:val)'), "\n")
endfunction
function! s:until(pat) abort
  let l:start = reltime()
  while s:screen() !~# a:pat && reltimefloat(reltime(l:start)) < 30
    sleep 20m
  endwhile
  return s:screen() =~# a:pat
endfunction
function! s:quit() abort
  call term_sendkeys(s:term, "\<C-\>\<C-N>:qa!\<CR>")
  let l:start = reltime()
  while term_getstatus(s:term) !~# 'finished' && reltimefloat(reltime(l:start)) < 10
    sleep 20m
  endwhile
endfunction
call s:start('-c', 'set shortmess-=I')
call TTrue(s:until(':cv lists all commands'), 'the hint')
call TMatch(term_getline(s:term, 30), '^\[Cavim\] :cv lists all commands, :help cavim', 'on the last line')
call TTrue(s:until('version \d\+\.\d\+'), 'the intro stays')
call TTrue(s:screen() !~# 'Press ENTER', 'no key to press')
call s:quit()
call s:start('-c', 'set shortmess-=I', 'm.sv')
call TTrue(s:until('endmodule'), 'with a file')
call term_sendkeys(s:term, ":echo 'ready'\<CR>")
call TTrue(s:until('ready'), 'started')
call TFalse(s:screen() =~# ':cv lists', 'no hint')
call s:quit()

" --- :help ----------------------------------------------------------------------------
for s:tag in ['cavim', ':cv', 'cavim-docs']
  execute 'help' s:tag
  call TEqual(expand('%:p'), g:cv_root . '/doc/cavim.txt', ':help ' . s:tag)
endfor
for s:doc in ['QUICKSTART.md', 'MANUAL.md']
  help cavim-docs
  call TTrue(search('docs/' . s:doc) > 0, s:doc . ' is named')
  execute 'normal! gf'
  call TEqual(resolve(expand('%:p')), resolve(g:cv_root . '/docs/' . s:doc), 'gf opens it')
endfor
helpclose
" The tags in the repository are those of the text.
let s:tmp = s:dir . '/doc'
call mkdir(s:tmp)
call writefile(readfile(g:cv_root . '/doc/cavim.txt', 'b'), s:tmp . '/cavim.txt', 'b')
execute 'helptags' fnameescape(s:tmp)
call TEqual(readfile(g:cv_root . '/doc/tags'), readfile(s:tmp . '/tags'), 'doc/tags is up to date (:helptags doc)')
for s:line in readfile(g:cv_root . '/doc/cavim.txt')
  if strdisplaywidth(s:line) > 80
    call TTrue(0, 'too wide for a window of 80 columns: ' . s:line)
  endif
  let s:command = matchstr(s:line, '^\t:\zscv\w\+$')
  call TTrue(empty(s:command) || index(map(cavim#commands#names(), 'tolower(v:val)'), s:command) >= 0, 'there is a command ' . s:command)
endfor

" --- the menus of gvim -------------------------------------------------------------------
let s:gvim = exepath(has('gui') ? v:progpath : 'gvim')
if empty(s:gvim) || !executable('xvfb-run')
  call TNote('gvim menus SKIPPED: needs gvim and xvfb-run')
else
  let s:out = s:dir . '/menus'
  call system('timeout 60 xvfb-run -a ' . shellescape(s:gvim) . ' -g -f -Nu ' . shellescape(g:cv_root . '/tests/minimal.vim')
        \ . ' -U NONE -i NONE --cmd "set guioptions-=M" -c ' . shellescape('call writefile(split(execute("silent! nmenu Lsp") . execute("silent! nmenu PopUp"), "\n"), ' . string(s:out) . ')')
        \ . ' -c "qa!" </dev/null')
  let s:menu = filereadable(s:out) ? join(readfile(s:out), "\n") : ''
  call TMatch(s:menu, 'LspGotoDefinition', 'the Lsp menu is there')
  call TMatch(s:menu, 'LspShowReferences', 'with what works')
  call TFalse(s:menu =~# 'LspGotoDeclaration\|LspGotoImpl\|LspGotoTypeDef\|LspOutgoingCalls\|LspIncomingCalls', 'and without what the server cannot do')
endif
call TDone()
