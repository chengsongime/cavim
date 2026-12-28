" :CvUpdate without a name: the impact list of an earlier module stays with the
" window and must not decide once the user works on another module.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_two')
let s:top = s:d . '/top.sv'
let s:before = readfile(s:top)
function! s:cfg(picks, answers) abort
  call cavim#config_set({'test_selects': a:picks, 'test_confirms': a:answers})
endfunction
function! s:instance(name) abort
  let l:text = readfile(s:top)
  let l:at = match(l:text, a:name)
  return join(l:text[l:at : match(l:text, ');', l:at)], "\n")
endfunction
execute 'edit' fnameescape(s:d . '/m1.sv')
call TTrue(TWaitForServer(), 'server ready')
call setline(3, '  input logic one_d,')
call append(3, '  input logic one_new')
CvImpact M_ONE
lclose
write
execute 'edit' fnameescape(s:d . '/m2.sv')
call TTrue(TWaitForServer(), 'server knows m2')
call setline(3, '  input logic two_d,')
call append(3, '  input logic two_new')
call cursor(2, 1)
call s:cfg([], [1, 1])
CvUpdate
call TMatch(s:instance('M_TWO'), '\.two_new', 'the module at the cursor is updated')
call TEqual(s:instance('M_ONE') =~# 'one_new', 0, 'the module of the old list is not')

" On a line that the list names, and in the list, its module is meant.
CvImpact M_ONE
call TEqual(getloclist(0, {'context': 1}).context.module, 'M_ONE', 'list of M_ONE')
for s:from in ['line', 'list']
  if s:from ==# 'line'
    lfirst
    call TEqual(expand('%:t'), 'top.sv', 'on the instance')
  else
    lopen
  endif
  " (one instance: the preview at once, not a menu with one line)
  call s:cfg([], [0])
  let g:cavim_last_select = []
  CvUpdate
  call TEqual(g:cavim_last_select, [], s:from . ': no menu')
  call TMatch(join(getbufline('CavimPreview', 1, '$'), "\n"), 'TOP\.u_one', s:from . ': the module of the list')
endfor
call TDone('test_update_module')
