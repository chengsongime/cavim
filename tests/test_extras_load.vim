" Bundled extra plugins: every one loads from the pinned packages, and the
" enable / disable options and a user's own copy are respected.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:all = ['matchit', 'comment', 'cfilter', 'editorconfig', 'vim-ingo-library',
      \ 'vim-mark', 'vim-repeat', 'vim-vsnip', 'vim-surround', 'vim-easy-align', 'vim-signify',
      \ 'fzf', 'fzf.vim']
call TEqual(cavim#extras#names(), s:all, 'load order')
" The test runner puts build/extras (scripts/fetch-extras.sh) or the bundle's
" pack dir on 'packpath'; nothing may be missing.
call TEqual(cavim#extras#status(), map(copy(s:all), 'v:val . ":loaded"'),
      \ 'all extras loaded (run scripts/fetch-extras.sh if missing)')
call TTrue(exists(':Mark') == 2 && exists(':EasyAlign') == 2 && exists(':SignifyToggle') == 2
      \ && exists(':Files') == 2 && exists(':Rg') == 2 && exists(':Cfilter') == 2,
      \ 'plugin commands defined')
call TTrue(executable('fzf') && executable('rg'), 'fzf and rg on PATH')
call TMatch(execute('CvInfo') . join(getline(1, '$'), "\n"),
      \ 'extras     : matchit:loaded .* fzf.vim:loaded', ':CvInfo lists extras')
bwipeout!

" Start a separate Vim with extra options set before the plugin loads and
" return its extras status.
function! s:status_with(cmd) abort
  let l:out = tempname()
  call system(printf('%s -Nu %s -i NONE -es --cmd %s -c %s -c "qa!" </dev/null',
        \ shellescape(v:progpath), shellescape(g:cv_root . '/tests/minimal.vim'),
        \ shellescape(a:cmd),
        \ shellescape('call writefile(cavim#extras#status() + [exists(":Mark")], "' . l:out . '")')))
  return filereadable(l:out) ? readfile(l:out) : ['no output']
endfunction

let s:st = s:status_with("let g:cv_test_cfg = {'extras': {'disable': ['vim-mark', 'fzf.vim', 'comment']}}")
call TEqual(s:st[5], 'vim-mark:disabled', 'disable: vim-mark skipped')
call TEqual(s:st[12], 'fzf.vim:disabled', 'disable: fzf.vim skipped')
call TEqual(s:st[1], 'comment:disabled', 'disable: built-in package skipped')
call TEqual(s:st[11], 'fzf:loaded', 'disable: others still load')
call TEqual(s:st[-1], '0', 'disabled plugin defines no commands')

let s:st = s:status_with("let g:cv_test_cfg = {'extras': {'enable': 0}}")
call TEqual(s:st, ['0'], 'enable=0: nothing loaded')

let s:st = s:status_with('let g:loaded_mark = 1')
call TEqual(s:st[5], 'vim-mark:user', "user's own copy is left alone")

call TDone('test_extras_load')
