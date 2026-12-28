" A project with several tops.  Only instances that have the other
" end below their own top are offered; when there are none, :Connect says so
" before it asks anything.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('connect_two_tops')
execute 'edit' fnameescape(s:dir . '/b_top.sv')
call TTrue(TWaitForServer(), 'server ready')

" The index of all three files, with (1) or without an elaboration.
function! s:ready(elaborated) abort
  for l:i in range(150)
    call cavim#index#invalidate()
    let l:src = filter(get(cavim#index#get(cavim#lsp#buffer_uri(), ['src', 'dst']), 'instances', []), 'v:val.module_name ==# "src"')
    if len(l:src) == (a:elaborated ? 6 : 4)
      return 1
    endif
    sleep 100m
  endfor
  return 0
endfunction

function! s:run(command, selects, confirms) abort
  call cavim#config_set({'test_selects': copy(a:selects), 'test_confirms': copy(a:confirms), 'test_inputs': []})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute a:command
  return execute('messages')
endfunction

call TTrue(s:ready(1), 'src: two plain, four generated')
let s:text = getline(1, '$')
call TMatch(s:run('Connect only_a only_b', ['unused'], []),
      \ 'a_top\.u_a (below a_top) and b_top\.u_b (below b_top) have no top in common', 'no common top')
call TEqual(g:cavim.test_selects, ['unused'], 'no common top: before any menu')
call TMatch(s:run('Connect a_top.u_src.o_irq b_top.u_dst.i_irq', ['unused'], []),
      \ 'a_top\.u_src (below a_top) and b_top\.u_dst (below b_top) have no top in common', 'paths: no common top')
call TEqual(g:cavim.test_selects, ['unused'], 'paths: before any menu')

call TMatch(s:run('Connect dst b_top', ['unused'], []), "no instances of 'b_top' found", 'no destination at all')
call TEqual(g:cavim.test_selects, ['unused'], 'no destination: before any menu')

" The destinations below the source's top only: 0 is the first of two.
let s:msg = s:run('Connect only_a dst', ['o_irq', 1, 'i_irq'], [0])
call TEqual(g:cavim.test_selects, [], 'destinations: source taken, one of two picked')
call TMatch(join(g:cavim_last_confirm_preview, "\n"), '^Connect a_top\.u_a\.o_irq -> a_top\.u_dst1\.i_irq ', 'destinations: route')

" The sources that have a destination: b_top.u_src, not the three of a_top.
let s:msg = s:run('Connect src only_b', ['o_irq', 'i_irq'], [1])
call TEqual(g:cavim.test_selects, [], 'sources: nothing to pick but the ports')
call TMatch(s:msg, 'source b_top\.u_src (the only src instance below b_top)', 'sources: which one is said')
call TMatch(s:msg, 'Connect: applied', 'sources: applied')
let s:now = join(getline(1, '$'), "\n")
let s:net = matchstr(s:now, 'src\s\+u_src\s*(\_s*\.o_irq\s*(\zs\w\+')
call TTrue(!empty(s:net), 'src gets a net')
call TMatch(s:now, 'only_b\s\+u_b\s*(\_s*\.i_irq\s*(' . s:net . ')', 'only_b reads it')
call TMatch(s:now, 'logic ' . s:net . ';', 'and it is declared')
silent! undo
call TEqual(getline(1, '$'), s:text, 'undone')

" An error keeps the top it is below from being elaborated, not the others.  The
" paths do not show the generate block then; what is in it is refused before the
" menus too, and two instances with a common parent below it can be connected.
function! s:reload() abort
  execute 'edit' fnameescape(s:dir . '/lazyverilog.toml')
  silent write!
  execute 'edit' fnameescape(s:dir . '/b_top.sv')
endfunction
call writefile(readfile(s:dir . '/design.f') + ['broken.sv'], s:dir . '/design.f')
call s:reload()
for s:i in range(150)
  call cavim#index#invalidate()
  let s:idx = cavim#index#get(cavim#lsp#buffer_uri(), ['src'])
  if !empty(filter(copy(get(s:idx, 'roots', [])), 'v:val.module_name ==# "c_top"')) | break | endif
  sleep 100m
endfor
call TTrue(s:ready(1), 'an error below another top: elaborated as before')
call writefile(readfile(s:dir . '/broken.sv') + ['bind a_top c_top u_none ();'], s:dir . '/broken.sv')
call s:reload()
call TTrue(s:ready(0), 'only the text of the generate block')
for s:to in ['a_top.u_dst0.i_irq', 'a_top.u_pair.u_dst.i_irq']
  call TMatch(s:run('Connect a_top.u_more.o_irq ' . s:to, ['unused'], []), 'is generated or arrayed', 'not elaborated: ' . s:to . ' refused')
  call TEqual(g:cavim.test_selects, ['unused'], 'not elaborated: ' . s:to . ' before any menu')
endfor
let s:msg = s:run('Connect a_top.u_pair.u_src.o_irq dst', ['i_irq'], [1])
call TEqual(g:cavim.test_selects, [], 'not elaborated: the only one with a common parent')
call TMatch(s:msg, 'Connect: applied', 'not elaborated: applied')
execute 'edit' fnameescape(s:dir . '/leaf.sv')
let s:now = join(getline(1, '$'), "\n")
let s:net = matchstr(s:now, 'src\s\+u_src\s*(\_s*\.o_irq\s*(\zs\w\+')
call TTrue(!empty(s:net), 'pair: src gets a net')
call TMatch(s:now, 'dst\s\+u_dst\s*(\_s*\.i_irq\s*(' . s:net . ')', 'pair: dst reads it')
call TDone('test_connect_two_tops')
