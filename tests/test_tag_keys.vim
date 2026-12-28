" CTRL-], CTRL-click and :tag go where gd goes, CTRL-T comes back; a tags file is
" still read for what the server does not know.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set hidden
let s:dir = TCopyFixture('connect_keep')
execute 'cd' fnameescape(s:dir)
edit core.sv
call TTrue(TWaitForServer(), 'server ready')

function! s:at(pat) abort
  edit core.sv
  call cursor(1, 1)
  call search(a:pat, 'c')
  return [expand('%:t'), line('.')]
endfunction
function! s:here() abort
  return [expand('%:t'), line('.'), expand('<cword>')]
endfunction
" Until the server has read the whole project.
for s:i in range(200)
  call s:at('\<fifo\>')
  silent! LspGotoDefinition
  if expand('%:t') ==# 'fifo.sv' | break | endif
  sleep 50m
endfor
let s:gd = s:here()
call TEqual(s:gd[0], 'fifo.sv', 'gd: the module')
let s:from = s:at('\<fifo\>')
execute "normal! \<C-]>"
call TEqual(s:here(), s:gd, 'CTRL-]: the same place')
execute "normal! \<C-T>"
call TEqual(s:here()[:1], s:from, 'CTRL-T: back')
call s:at('nowhere')
tag fifo
call TEqual(s:here(), s:gd, ':tag of a name')

" what nobody knows: one line, no key to press
function! s:error(command) abort
  let l:said = ''
  try
    execute a:command
  catch
    let l:said = v:exception
  endtry
  return l:said
endfunction
messages clear
call TMatch(s:error('tag no_such_name'), 'E426', 'a name that is not there')
call TFalse(execute('messages') =~# 'E433', 'without a word about a tags file')

" a tags file
call writefile(["no_such_name\ttop.sv\t/^module top/"], 'tags')
set tags=./tags,tags
call TEqual(s:error('tag no_such_name'), '', 'a tags file knows it')
call TEqual(expand('%:t'), 'top.sv', 'and is used')

" a 'tagfunc' of the user stays
function! g:Mine(...) abort
  return v:null
endfunction
set tagfunc=g:Mine
edit uart.sv
call TEqual(&tagfunc, 'g:Mine', 'a tagfunc of the user stays')
call TDone()
