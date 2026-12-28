" Every key of the Verilog buffers leaves a mapping of the user's alone:
" global ones and one of the user's own FileType autocommand.  The
" plugin's own keys are not taken for the user's when the buffer is attached again.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:all = [['n', 'gd'], ['n', 'gr'], ['n', 'K'], ['n', '<Leader>rn'], ['n', '<Leader>ca'], ['x', '<Leader>ca'],
      \ ['n', '<Leader>vd'], ['n', '<Leader>f'], ['x', '<Leader>f'], ['n', '<Leader>rt'], ['n', '<Leader>rw'],
      \ ['n', ']d'], ['n', '[d'], ['n', '<Leader>d'], ['n', '<Leader>pd'], ['n', '<Leader>pr'], ['n', '<Leader>o'],
      \ ['n', '<Leader>+'], ['x', '<Leader>+'], ['x', '<Leader>-']]
let s:dir = tempname()
call mkdir(s:dir)

" ---- nothing mapped by the user: all of them are ours ----
execute 'edit' s:dir . '/a.sv'
call TEqual(b:cavim_nav_kept, [], 'nothing kept')
let s:ours = {}
for [s:m, s:k] in s:all
  let s:ours[s:m . s:k] = maparg(s:k, s:m)
  call TEqual(get(maparg(s:k, s:m, 0, 1), 'buffer', 0), 1, s:m . ' ' . s:k . ': a key of the buffer')
endfor
call TEqual(s:ours['ngd'], ':LspGotoDefinition<CR>', 'gd goes to the definition')

" ---- the user's global mappings ----
for [s:m, s:k] in s:all
  execute s:m . 'noremap' s:k ':UserKey<CR>'
endfor
execute 'edit' s:dir . '/b.sv'
for [s:m, s:k] in s:all
  let s:have = maparg(s:k, s:m, 0, 1)
  call TEqual([s:have.rhs, s:have.buffer], [':UserKey<CR>', 0], s:m . ' ' . s:k . ": the user's stays")
endfor
call TEqual(b:cavim_nav_kept, s:all, 'all of them reported as kept')
for [s:m, s:k] in s:all
  execute s:m . 'unmap' s:k
endfor

" ---- a mode at a time, and the user's buffer mapping ----
xnoremap <Leader>f :UserFormat<CR>
augroup user_keys
  autocmd!
  autocmd FileType systemverilog nnoremap <buffer> K :UserK<CR>
augroup END
execute 'edit' s:dir . '/c.sv'
call TEqual(maparg('<Leader>f', 'x'), ':UserFormat<CR>', "Visual <Leader>f: the user's")
call TEqual(maparg('<Leader>f', 'n'), ':CvFormat<CR>', 'Normal <Leader>f: ours')
call TEqual(maparg('K', 'n'), ':UserK<CR>', "the user's K of the buffer")
autocmd! user_keys
xunmap <Leader>f

" ---- the same buffer attached again: our own keys are not the user's ----
execute 'edit' s:dir . '/d.sv'
doautocmd FileType systemverilog
call TEqual(b:cavim_nav_kept, [], 'attached again: nothing kept')
for [s:m, s:k] in s:all
  call TEqual(maparg(s:k, s:m), s:ours[s:m . s:k], s:m . ' ' . s:k . ': still ours')
endfor
call TDone('test_keys_kept')
