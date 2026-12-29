" The completion menu.  It opens while typing, no entry chosen (yegappan/lsp sets
" 'completeopt'), and with <C-Space> or <C-x><C-o>; with auto_complete = 0 only
" with these keys, its first entry chosen.
"   <CR>   takes the entry chosen with <Down> or <C-n>, as <C-y> does (a module
"          name becomes its instance, a snippet its body); with none chosen it
"          is a line break.
"   <C-e>  closes the menu until the next character is typed.  Its end counts
"          as a change of the text, for which yegappan/lsp opened it again.

function! cavim#complete#attach() abort
  " (yegappan/lsp sets it only without the menu while typing, and decides on that
  " when the server is added, before our options.)
  setlocal omnifunc=g:LspOmniFunc
  if !cavim#config().auto_complete
    " Vim's default asks for a preview window; a value of the user's stays.
    if &g:completeopt ==# 'menu,preview'
      setlocal completeopt=menuone,popup,noinsert
    endif
    if empty(&completepopup)
      set completepopup=width:80,highlight:Pmenu,align:item,border:off
    endif
  else
    augroup cavim_complete
      autocmd! * <buffer>
      autocmd TextChangedI <buffer> call cavim#complete#path()
    augroup END
  endif
  for l:key in ['<CR>', '<kEnter>']
    execute 'inoremap <silent> <expr> <buffer>' l:key 'cavim#complete#enter()'
  endfor
  " Not over a key of the user's own.  <C-Space> is the key of other editors; in a
  " terminal it is <C-@>, which would insert the text typed last once more.
  for l:key in ['<C-Space>', '<C-@>']
    " (<Ignore>: plugin/cavim.vim, for the other files)
    if index(['', '<Ignore>'], maparg(l:key, 'i')) >= 0
      execute 'inoremap <silent> <expr> <buffer>' l:key 'cavim#complete#ask()'
    endif
  endfor
  if empty(maparg('<C-e>', 'i'))
    inoremap <silent> <expr> <buffer> <C-e> cavim#complete#close()
  endif
endfunction

" `include "dir/: the files, at the quote and at every slash.  (yegappan/lsp asks
" behind a letter, or a character the server names; these are neither.)
function! cavim#complete#path() abort
  if strpart(getline('.'), 0, col('.') - 1) =~# '^\s*`include\s*["<]\%([^">]*/\)\=$'
    call lsp#completion#LspComplete(v:true)
  endif
endfunction

" <C-Space>: the menu with its first entry chosen, also where typing has opened
" it with none chosen.  (<Down> does not insert the entry; <C-n> does.)
function! cavim#complete#ask() abort
  return pumvisible() ? "\<Down>" : "\<C-x>\<C-o>\<C-r>=cavim#complete#first()\<CR>"
endfunction

function! cavim#complete#first() abort
  return pumvisible() && complete_info(['selected']).selected < 0 ? "\<Down>" : ''
endfunction

function! cavim#complete#enter() abort
  if pumvisible() && complete_info(['selected']).selected >= 0
    return "\<C-y>"
  endif
  " (A line break: of the user's own <CR> if there is one, vim-endwise for example.)
  return (pumvisible() ? "\<C-y>" : '') . cavim#others#pass('<CR>', 'i')
endfunction

function! cavim#complete#close() abort
  return pumvisible() ? "\<C-e>\<Cmd>call cavim#complete#closed()\<CR>" : "\<C-e>"
endfunction

" Vim fires TextChangedI for the closed menu before it waits for a key, and a
" timer runs while it waits: that one event is left out.
let s:ignored = 0
function! cavim#complete#closed() abort
  if s:ignored || index(split(&eventignore, ','), 'TextChangedI') >= 0
    return
  endif
  let s:ignored = 1
  set eventignore+=TextChangedI
  call timer_start(0, function('s:listen'))
endfunction

function! s:listen(timer) abort
  let s:ignored = 0
  set eventignore-=TextChangedI
endfunction
