" gvim for the README recordings (record.sh).
set nocompatible encoding=utf-8
scriptencoding utf-8
filetype plugin indent on
syntax on
set hidden noswapfile viminfo= shortmess+=I ignorecase smartcase
set tabstop=4 shiftwidth=4 expandtab number laststatus=2 showcmd scrolloff=2
set signcolumn=no nowrap mouse=a wildmenu belloff=all
set guioptions=c guicursor+=a:blinkon0
set guifont=JetBrains\ Mono\ 13
set guifontwide=Noto\ Sans\ Mono\ CJK\ SC\ 13
set linespace=2 background=dark termguicolors
set statusline=%<%f\ %h%m%r%=%y\ \ %l:%c\ \ %P
silent! colorscheme retrobox
let &runtimepath = $CV_ROOT . ',' . &runtimepath . ',' . $CV_ROOT . '/after'
let &packpath = $CV_ROOT . '/build/extras,' . $VIMRUNTIME
for s:d in glob($CV_ROOT . '/build/extras/pack/*/opt/lsp', 0, 1)
  let &runtimepath .= ',' . s:d
endfor
packadd lsp
let g:cavim = {'lsp_path': $CV_SERVER . '/bin/lazyverilog-lsp'}
