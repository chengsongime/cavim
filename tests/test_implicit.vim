" Projects without lazyverilog.toml (server "implicit project").
"   CV_IMPLICIT_CASE=vcs  (default) fixture is a checkout (.git), Vim's cwd is
"                         elsewhere: the checkout root must be the project.
"   CV_IMPLICIT_CASE=sub  checkout, Vim started in a subdirectory of it: the
"                         checkout root (not cwd) must still be the project.
"   CV_IMPLICIT_CASE=cwd  no VCS, Vim started inside the project directory.
" The thin wrappers test_implicit_sub.vim / test_implicit_cwd.vim set the case.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:case = get(g:, 'cv_implicit_case', empty($CV_IMPLICIT_CASE) ? 'vcs' : $CV_IMPLICIT_CASE)
let s:dir = TCopyFixture('implicit')
call TTrue(!filereadable(s:dir . '/lazyverilog.toml'), 'fixture has no lazyverilog.toml')
if s:case ==# 'vcs'
  call mkdir(s:dir . '/.git', 'p')
  call writefile(['ref: refs/heads/main'], s:dir . '/.git/HEAD')
  cd /
elseif s:case ==# 'sub'
  call mkdir(s:dir . '/.git', 'p')
  call writefile(['ref: refs/heads/main'], s:dir . '/.git/HEAD')
  execute 'cd' fnameescape(s:dir . '/rtl')
else
  execute 'cd' fnameescape(s:dir)
endif

execute 'edit' s:dir . '/rtl/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
let s:srv = cavim#lsp#server()
call TNote(s:case . ' workspaceFolders: ' . string(get(s:srv, 'workspaceFolders', [])))
call TEqual(get(s:srv, 'workspaceFolders', []), [s:dir . '/'], 'workspace folder is the project root')

" The leaf module lives in a file that was never opened: only the implicit
" index can resolve it.  Indexing runs on its own thread, so retry.
let s:found = 0
let s:waited = 0
while s:waited < 15000
  let s:res = cavim#lsp#execute('lazyverilog.rtlTree', [cavim#lsp#buffer_uri()])
  let s:kids = s:res.ok && type(s:res.result) == v:t_dict ? get(s:res.result, 'children', []) : []
  if !empty(s:kids) && get(s:kids[0], 'file', '') =~# '/ip/m_leaf\.sv$'
    let s:found = 1
    break
  endif
  sleep 250m
  let s:waited += 250
endwhile
call TTrue(s:found, 'RtlTree resolves m_leaf to ip/m_leaf.sv')
call TNote('rtltree child: ' . string(get(s:kids, 0, {})))

" Go to definition on the instance's module name jumps into the unopened file.
call cursor(search('m_leaf u_leaf', 'n'), 5)
LspGotoDefinition
let s:waited = 0
while expand('%:t') !=# 'm_leaf.sv' && s:waited < 5000
  sleep 100m
  let s:waited += 100
endwhile
call TEqual(expand('%:t'), 'm_leaf.sv', 'go to definition opens ip/m_leaf.sv')

" checkout_root(): a checkout at $HOME or above is not a project; one below is.
if s:case ==# 'vcs'
  let s:home = TCopyFixture('implicit')
  call mkdir(s:home . '/.git', 'p')
  call writefile(['ref: refs/heads/main'], s:home . '/.git/HEAD')
  call mkdir(s:home . '/stray/.git', 'p')
  call mkdir(s:home . '/proj/.git', 'p')
  call writefile(['ref: refs/heads/main'], s:home . '/proj/.git/HEAD')
  let s:saved_home = $HOME
  let $HOME = s:home
  call TEqual(cavim#lsp#checkout_root(s:home . '/rtl/m_top.sv'), '', 'dotfiles repo in $HOME ignored')
  call TEqual(cavim#lsp#checkout_root(s:home . '/stray/a.sv'), '', 'empty .git dir is no checkout')
  call TEqual(cavim#lsp#checkout_root(s:home . '/proj/a/b.sv'), s:home . '/proj', 'checkout below $HOME found')
  let $HOME = s:saved_home
endif

call TDone('test_implicit_' . s:case)
