" The completion menu.  It opens with <C-x><C-o>, its first entry chosen, or
" while typing (auto_complete = 1; then yegappan/lsp sets 'completeopt').
"   <CR>   takes the entry chosen with <Down> or <C-n>, as <C-y> does (a module
"          name becomes its instance, a snippet its body); with none chosen it
"          is a line break.
"   <C-e>  closes the menu until the next character is typed.  Its end counts
"          as a change of the text, for which yegappan/lsp opened it again.

function! cavim#complete#attach() abort
  if !cavim#config().auto_complete
    " (yegappan/lsp decides on this when the server is added, before our options.)
    setlocal omnifunc=g:LspOmniFunc
    " Vim's default asks for a preview window; a value of the user's stays.
    if &g:completeopt ==# 'menu,preview'
      setlocal completeopt=menuone,popup,noinsert
    endif
    if empty(&completepopup)
      set completepopup=width:80,highlight:Pmenu,align:item,border:off
    endif
  endif
  for l:key in ['<CR>', '<kEnter>']
    execute 'inoremap <silent> <expr> <buffer>' l:key 'cavim#complete#enter()'
  endfor
  " Not over a key of the user's own.  <C-Space> is the key of other editors; in a
  " terminal it is <C-@>, which would insert the text typed last once more.
  for l:key in ['<C-Space>', '<C-@>']
    " (<Ignore>: plugin/cavim.vim, for the other files)
    if index(['', '<Ignore>'], maparg(l:key, 'i')) >= 0
      execute 'inoremap <silent> <buffer>' l:key '<C-x><C-o>'
    endif
  endfor
  if empty(maparg('<C-e>', 'i'))
    inoremap <silent> <expr> <buffer> <C-e> cavim#complete#close()
  endif
endfunction

function! cavim#complete#enter() abort
  if !pumvisible()
    return "\<CR>"
  endif
  return complete_info(['selected']).selected >= 0 ? "\<C-y>" : "\<C-y>\<CR>"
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
