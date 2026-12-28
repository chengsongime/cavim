" The instance index names generate scopes and array indices,
" leaves out inactive branches, and a module missing only in a branch that
" never elaborates does not make the search incomplete, so Connect takes
" the only instance without a picker.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('connect_generate')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
for s:i in range(100)
  call cavim#index#invalidate()
  let s:idx = cavim#index#get(s:uri, [])
  if len(get(s:idx, 'instances', [])) == 4
    break
  endif
  sleep 100m
endfor
call TEqual(sort(map(copy(get(s:idx, 'instances', [])), 'v:val.hierarchical_path')),
      \ ['top.gen_buf[0].u_buf', 'top.gen_buf[1].u_buf', 'top.u_dst', 'top.u_src'], 'elaborated paths only')
call TEqual([get(s:idx, 'complete', 0), get(s:idx, 'unresolved', 0)], [v:true, []], 'complete, nothing unresolved')
call TEqual(map(filter(copy(s:idx.instances), 'v:val.module_name ==# "buf_cell"'),
      \ '[v:val.requires_elaboration, v:val.parent_path, v:val.line]'), [[v:true, 'top', 6], [v:true, 'top', 6]],
      \ 'generated instances point at their statement')

" The only src and dst: no instance picker, straight to the ports.
let g:cavim_last_confirm_preview = []
call cavim#config_set({'test_selects': ['o_irq', 'i_irq', -1], 'test_confirms': [0], 'test_inputs': []})
messages clear
Connect src dst
call TEqual(g:cavim.test_selects, [-1], 'no instance picker')
call TEqual(g:cavim.test_confirms, [], 'reached the preview')
call TMatch(join(g:cavim_last_confirm_preview), '^Connect top\.u_src\.o_irq -> top\.u_dst\.i_irq ', 'route')
call TTrue(execute('messages') !~# 'incomplete', 'no incomplete-search warning')

" A generated instance by the path the source view writes is refused.
call cavim#config_set({'test_selects': [], 'test_confirms': [], 'test_inputs': []})
messages clear
Connect top.u_src.o_irq top.u_buf.i_a
call TMatch(execute('messages'), 'top\.gen_buf\[\d\]\.u_buf is generated or arrayed', 'generated instance refused')
call TFalse(&modified, 'nothing changed')
call TDone('test_connect_generate')
