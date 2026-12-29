" The system gvimrc of the bundle: the font is looked up without the user's
" login shell (csh runs all of ~/.cshrc first), and the first rest of the cursor
" does not fill menus from hundreds of files.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:rc = ''
for s:f in [g:cv_root . '/scripts/el7/bundle/system-gvimrc', $VIM . '/gvimrc']
  if empty(s:rc) && filereadable(s:f)
    let s:rc = s:f
  endif
endfor
call TTrue(!empty(s:rc), 'the system gvimrc')
let s:dir = tempname()
call mkdir(s:dir, 'p')
call writefile(['#!/bin/sh', 'echo "$@" >> ' . s:dir . '/log', 'exec /bin/sh "$@"'], s:dir . '/csh')
call setfperm(s:dir . '/csh', 'rwxr-xr-x')
call writefile(['#!/bin/sh', 'echo "Some Font,Other Name"', 'echo "Cavim Test Mono"'], s:dir . '/fc-list')
call setfperm(s:dir . '/fc-list', 'rwxr-xr-x')
let $PATH = s:dir . ':' . $PATH
let &shell = s:dir . '/csh'
set shellcmdflag=-c shellredir=>%s
augroup SetupLazyloadMenus
  autocmd CursorHold * let g:filled = 1
augroup END
let g:cavim_gui = {}
execute 'source' fnameescape(s:rc)

call TEqual(exists('#SetupLazyloadMenus#CursorHold'), 0, 'the menus wait until they are asked for')
call TEqual(CavimPickFont(['Not There', 'cavim test mono', 'Last']), 'cavim test mono', 'the font fontconfig has')
call TEqual(CavimPickFont(['Other Name', 'Last']), 'Other Name', 'by its second name')
call TEqual(CavimPickFont(['Not There', 'Last']), 'Last', 'none of them: the last')
call TEqual(CavimPickFont([]), '', 'no fonts')
call TFalse(filereadable(s:dir . '/log'), 'the login shell was not started')
call TEqual([&shell, &shellcmdflag, &shellredir], [s:dir . '/csh', '-c', '>%s'], 'the shell options are back')
let $PATH = '/nonexistent'
call TEqual(CavimPickFont(['A', 'Last']), 'Last', 'no fc-list')
call TDone()
