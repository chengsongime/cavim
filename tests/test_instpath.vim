" Instance paths.  Y on a forward RtlTree row copies
" root.inst.inst; :cvpath copies the path of the instance the cursor is in,
" from the tree jump that opened the window, else picked from all instances.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('tree_view')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 600m
set columns=200

call cavim#tree#open(0, 1)
let s:tb = cavim#ui#find_buffer('CavimRtlTree')
function! s:totree() abort
  call win_gotoid(cavim#ui#window_for_buffer(s:tb))
endfunction
function! s:row(pat) abort
  return match(getbufline(s:tb, 1, '$'), a:pat) + 1
endfunction
function! s:yank(pat) abort
  call s:totree()
  call setreg('"', '')
  call cursor(s:row(a:pat), 1)
  normal Y
  return getreg('"')
endfunction

call TEqual(s:yank('^top '), 'top', 'Y on the root: its module')
call TEqual(s:yank('(u_a)'), 'top.u_core.u_a', 'Y on u_a')
call TEqual(s:yank('(u_b)'), 'top.u_core.u_b', 'Y on u_b: same module, other instance')
call TEqual(s:yank('(u_l)'), 'top.u_uart.u_l', 'Y on u_l')
call TMatch(execute('1messages'), 'Copied to ".*: top.u_uart.u_l$', 'says what was copied')
call cursor(s:row('(u_core)'), 1)
normal! zc
call TEqual(s:yank('(u_core)'), 'top.u_core', 'Y on a folded row')
normal! zR
call cavim#config_set({'rtltree': {'show_instance_name': 0}})
call cavim#tree#refresh()
call TTrue(s:row('(u_a)') == 0, 'instance names hidden')
call s:totree()
call cursor(6, 1)
normal Y
call TEqual(getreg('"'), 'top.u_core.u_a', 'hidden instance names: path unchanged')
call cavim#config_set({'rtltree': {'show_instance_name': 1}})
call cavim#tree#refresh()

" --- :cvpath after jumps: two windows on one file, two instances ------------
call s:totree()
call cursor(s:row('(u_a)'), 1)
call cavim#tree#jump('')
let s:wa = win_getid()
call TEqual(expand('%:t'), 'leaf.sv', 'jumped into core/leaf.sv')
call setreg('"', '')
CvPath
call TEqual(getreg('"'), 'top.u_core.u_a', ':cvpath in the window opened from u_a')
call s:totree()
call cursor(s:row('(u_b)'), 1)
call cavim#tree#jump('split')
let s:wb = win_getid()
call TTrue(s:wb != s:wa && bufnr('%') == winbufnr(s:wa), 'same file in a second window')
CvPath
call TEqual(getreg('"'), 'top.u_core.u_b', ':cvpath in the window opened from u_b')
call win_gotoid(s:wa)
CvPath
call TEqual(getreg('"'), 'top.u_core.u_a', 'first window still u_a')

" --- opened directly: pick among the instances; one instance: no question ---
tabnew
execute 'edit' fnameescape(s:dir . '/core/leaf.sv')
let g:cavim.test_selects = [1]
CvPath
call TEqual(get(g:, 'cavim_last_select', []), ['top.u_core.u_a', 'top.u_core.u_b'], 'both instances offered')
call TEqual(getreg('"'), 'top.u_core.u_b', 'picked u_b')
CvPath
call TEqual(g:cavim.test_selects, [], 'remembered for this window: not asked again')
call TEqual(getreg('"'), 'top.u_core.u_b', 'same path')
execute 'edit' fnameescape(s:dir . '/uart tx/leaf.sv')
let g:cavim.test_selects = [5]
CvPath
call TEqual(getreg('"'), 'top.u_uart.u_l', 'one instance: copied without a question')
call TEqual(g:cavim.test_selects, [5], 'no question asked')
let g:cavim.test_selects = [-1]
execute 'edit' fnameescape(s:dir . '/core/leaf.sv')
call setreg('"', 'before')
CvPath
call TEqual(getreg('"'), 'before', 'picker cancelled: nothing copied')
execute 'edit' fnameescape(s:dir . '/top.sv')
CvPath
call TEqual(getreg('"'), 'top', 'the top module: its name')
tabclose

" --- a tree rooted at a submodule says the path is relative to it -----------
" right after opening (not parsed yet): the tree waits for the parse
execute 'edit' fnameescape(s:dir . '/core/core.sv')
call cavim#tree#open(0, 1)
call TMatch(getbufline(s:tb, 4)[0], '^core ', 'tree rooted at core right after opening the file')
call TEqual(s:yank('(u_a)'), 'core.u_a', 'tree rooted at core: core.u_a')
call TMatch(execute('1messages'), 'relative to the tree root core, not a top', 'says it is relative to core')
call TEqual(getbufline(s:tb, 2, 3), ['Keys (Ctrl-W l first): [Enter] jump  [q] exit  [r] refresh',
      \ '[Y] copy path  [o] split  [v] vsplit  [t] tab'], 'Y in the key lines, and how to get there')

" --- the cursor above the only module of a file ------------------------------
execute 'edit' fnameescape(s:dir . '/uart tx/leaf.sv')
call append(0, ['// module of_a_comment (', '// licence', ''])
call cursor(1, 1)
call TEqual([cavim#instpath#cursor_module(), cavim#instpath#module()], ['', matchstr(getline(search('^module', 'n')), 'module \zs\w\+')], 'the only module')
CvPath
call TEqual(getreg('"'), 'top.u_uart.u_l', ':cvpath from the licence')
call append('$', ['module second;', 'endmodule'])
call cursor(1, 1)
call TEqual(cavim#instpath#module(), '', 'two modules: none is meant')
silent %delete _
call setline(1, ['module one;', 'endmodule', 'package p;', '', 'endpackage', ''])
call cursor(4, 1)
call TEqual(cavim#instpath#module(), '', 'in a package: not about the module')
call cursor(6, 1)
call TEqual(cavim#instpath#module(), 'one', 'below both')
silent edit!

call TDone('test_instpath')
