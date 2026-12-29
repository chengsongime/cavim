" Minimal vimrc for headless tests: load yegappan/lsp and this plugin.
" Portable: the plugin root is derived from this file's location.  Optional
" environment overrides (used by the offline bundle's self-test):
"   CAVIM_LSP       path of the lazyverilog-lsp executable
"   CAVIM_PACKPATH  extra 'packpath' entry that contains pack/*/opt/lsp
set nocompatible
" As in the bundle's vimrc.  In a zh_CN.GB18030 or C locale Vim starts with
" another one, and scripts with UTF-8 text in them do not even load.
set encoding=utf-8
" Without the directories of whoever runs the tests: a plugin in ~/.vim would load
" too, and one error in it stops every test.
let s:config = empty($XDG_CONFIG_HOME) ? expand('~/.config') : $XDG_CONFIG_HOME
for s:home in [expand('~/.vim'), s:config . '/vim']
  let &runtimepath = join(filter(split(&runtimepath, ','), {_, d -> index([s:home, s:home . '/after'], d) < 0}), ',')
endfor
filetype plugin indent on
syntax on
set hidden
set noswapfile
" A busy disk takes seconds for that, and tests measure how long a :write waits.
set nofsync
set shortmess+=I
" As in the bundle's vimrc: a pattern without \C (or =~#) ignores case then.
set ignorecase smartcase
" The tests must not write to the ~/.viminfo of whoever runs them.
set viminfo=
" Nor to their Verdi preferences, favourites and lint baselines.
if empty($XDG_DATA_HOME) && !empty($CAVIM_TEST_SCRATCH)
  let $XDG_DATA_HOME = $CAVIM_TEST_SCRATCH . '/data-' . getpid()
endif

" The developer's own fzf settings are kept by the plugin, as a user wants;
" here they would change which files a test sees.
unlet! $FZF_DEFAULT_COMMAND $FZF_DEFAULT_OPTS $RIPGREP_CONFIG_PATH
let g:cv_root = fnamemodify(resolve(expand('<sfile>:p')), ':h:h')
let &runtimepath = g:cv_root . ',' . &runtimepath . ',' . g:cv_root . '/after'
if !empty($CAVIM_PACKPATH)
  " Not ~/.vim: a copy of the plugin installed there would load as well.
  let &packpath = $CAVIM_PACKPATH . ',' . $VIMRUNTIME
endif
packadd lsp

if !empty($CAVIM_LSP)
  let s:lsp = $CAVIM_LSP
elseif executable('lazyverilog-lsp')
  let s:lsp = exepath('lazyverilog-lsp')
else
  let s:lsp = expand('~/.local/bin/lazyverilog-lsp')
endif

" CV_NO_USER_CFG=1: run as a new user who has not set g:cavim.
if $CV_NO_USER_CFG !=# '1'
  let g:cavim = {
        \ 'lsp_path': s:lsp,
        \ 'auto_confirm': 1,
        \ }
  " Test hook: a sub-Vim started with --cmd 'let g:cv_test_cfg = {...}' adds
  " options that must be in place before the plugin loads.
  call extend(g:cavim, get(g:, 'cv_test_cfg', {}))
elseif exists('g:cv_test_cfg')
  " A sub-Vim whose test needs options: set just those, nothing a new user
  " would not have set.  Without g:cv_test_cfg the variable stays undefined.
  let g:cavim = copy(g:cv_test_cfg)
endif
