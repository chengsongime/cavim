" With [design] top set, :Connect looks below that top: the
" instances of a top that is not part of the design are not offered, and what
" cannot be expanded there does not make the search incomplete.  Without it
" the warning about such a branch comes once.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('connect_tops')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  call cavim#index#invalidate()
  let s:idx = cavim#index#get(cavim#lsp#buffer_uri(), ['src'])
  if len(get(s:idx, 'instances', [])) == 2
    break
  endif
  sleep 100m
endfor
call TEqual([len(s:idx.instances), get(s:idx, 'complete', 1)], [2, v:false], 'src below both tops, axi_top is incomplete')

function! s:run(command, selects) abort
  call cavim#config_set({'test_selects': copy(a:selects), 'test_confirms': [0], 'test_inputs': []})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute a:command
  let s:preview = join(g:cavim_last_confirm_preview, "\n")
  return execute('messages')
endfunction

let s:msg = s:run('Connect src dst', ['o_irq', 'i_irq'])
call TEqual(g:cavim.test_selects, [], 'top: no instance picker, straight to the ports')
call TMatch(s:msg, 'source top\.u_core\.u_src (the only src instance below top)', 'top: which one is said')
call TMatch(s:preview, '^Connect top\.u_core\.u_src\.o_irq -> top\.u_core\.u_dst\.i_irq ', 'top: route')
call TTrue(s:preview !~# 'incomplete', 'top: nothing is missing below it')
" A path below the other top still works, and its other end is looked for there.
call s:run('Connect axi_top.u_core.u_src.o_irq dst', [0, 'i_irq'])
call TMatch(s:preview, '^Connect axi_top\.u_core\.u_src\.o_irq -> axi_top\.u_core\.u_dst\.i_irq ', 'path below the other top')

let s:toml = readfile(s:dir . '/lazyverilog.toml')
call writefile(filter(s:toml, 'v:val !~# "^top"'), s:dir . '/lazyverilog.toml')
call cavim#index#invalidate()
let s:msg = s:run('Connect src dst', [1, 'o_irq', 0, 'i_irq'])
call TEqual(g:cavim.test_selects, [], 'no top: instances are picked')
call TEqual(count(s:msg, 'branch(es) not expanded'), 1, 'no top: the warning comes once')
call TMatch(s:preview, '\[WARN\] instance search incomplete: 1 branch(es) not expanded', 'no top: preview warns')
call TFalse(&modified, 'nothing changed')
call TDone('test_connect_tops')
