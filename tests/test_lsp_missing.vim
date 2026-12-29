" The LSP client is not there, or does not load because of the 'encoding' in the
" user's vimrc: the message at the start says which.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
let s:tmp = tempname()
call mkdir(s:tmp . '/none', 'p')
let s:lsp = filter(split(&packpath, ','), {_, d -> !empty(glob(d . '/pack/*/*/lsp/autoload/lsp/options.vim'))})

" (A copy of the plugin: in the bundle the client is beside it and is always found.)
let s:root = s:tmp . '/cavim'
call mkdir(s:root)
call system('cd ' . shellescape(g:cv_root) . ' && cp -r $(ls -d plugin autoload ftdetect ftplugin indent syntax after 2>/dev/null) ' . shellescape(s:root))

function! s:start(encoding, packpath) abort
  call writefile(['set nocompatible', 'set encoding=' . a:encoding,
        \ 'let &packpath = ' . string(a:packpath), 'let &runtimepath = ' . string(s:root . ',' . $VIMRUNTIME),
        \ 'silent! packadd lsp'], s:tmp . '/rc.vim')
  call delete(s:tmp . '/out')
  call system(printf('%s -es -Nu %s -i NONE -n -c %s -c "qa!" < /dev/null', shellescape(v:progpath), s:tmp . '/rc.vim',
        \ shellescape(printf("call writefile([&encoding] + split(execute('messages'), '\\n'), '%s/out')", s:tmp))))
  return filereadable(s:tmp . '/out') ? join(readfile(s:tmp . '/out'), "\n") : 'no output'
endfunction

call TTrue(!empty(s:lsp), 'the tests have the LSP client')
let s:out = s:start('utf-8', s:tmp . '/none')
call TMatch(s:out, '^utf-8\n\_.*yegappan/lsp not found', 'not installed')
let s:out = s:start('cp936', s:tmp . '/none')
call TMatch(s:out, 'yegappan/lsp not found', 'not installed, cp936')
for s:enc in ['cp936', 'euc-cn']
  let s:out = s:start(s:enc, join(s:lsp, ','))
  call TMatch(s:out, "LSP client does not load with 'encoding' " . s:enc . ': delete "set encoding=..." from \~/.vimrc', s:enc . ': the reason')
  call TTrue(s:out !~# 'yegappan/lsp not found', s:enc . ': not "not found"')
endfor
let s:out = s:start('utf-8', join(s:lsp, ','))
call TTrue(s:out !~# 'LSP client does not load\|yegappan/lsp not found' && s:out =~# '^utf-8', 'utf-8: no message: ' . s:out)
call TDone('test_lsp_missing')
