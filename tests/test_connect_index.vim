" Exercise the real server, including the two cursor forms.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('connect_keep')
execute 'edit' fnameescape(s:dir . '/core.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:uri = cavim#lsp#buffer_uri()
let s:items = ['fifo', 'uart']
for s:i in range(100)
  call cavim#index#invalidate()
  let s:idx = cavim#index#get(s:uri, s:items)
  if len(get(s:idx, 'instances', [])) == 2 && s:idx.complete
    break
  endif
  sleep 100m
endfor
call TEqual(len(get(s:idx, 'instances', [])), 2, 'two indexed endpoints')
call cavim#index#invalidate()
call cavim#index#reset_stats()
let s:idx = cavim#index#get(s:uri, s:items)
call TEqual(cavim#index#get(s:uri, reverse(copy(s:items))), s:idx, 'order independent')
call TEqual(cavim#index#stats(), {'requests': 1, 'hits': 1}, 'cold then warm')
let s:fifo = filter(copy(s:idx.instances), 'v:val.module_name ==# "fifo"')[0]
call TEqual([s:fifo.parent_path, s:fifo.hierarchical_path, s:fifo.file_uri, s:fifo.line],
      \ ['top.u_core', 'top.u_core.u_fifo', s:uri, 7], 'source location and parent')
call TEqual(s:fifo.modules, ['top', 'core', 'fifo'], 'route modules')
call TTrue(s:fifo.end_line >= 10, 'includes port connections')
call setline(1, getline(1) . '  ')
call cavim#index#get(s:uri, s:items)
call TEqual(cavim#index#stats().requests, 2, 'changedtick')
write
call cavim#index#get(s:uri, s:items)
call TEqual(cavim#index#stats().requests, 3, 'save')
let s:cfg = s:dir . '/lazyverilog.toml'
for s:n in [1, 2]
  call writefile(['# profile ' . s:n], s:cfg, 'a')
  call cavim#index#get(s:uri, s:items)
  call TEqual(cavim#index#stats().requests, 3 + s:n, 'external config edit ' . s:n)
endfor
CvRescan
call cavim#index#get(s:uri, s:items)
call TEqual(cavim#index#stats().requests, 6, 'explicit rescan')
call cursor(10, 11)
for [s:args, s:extra] in [
      \ ['fifo uart', [['o_full', 'i_hold'], []]],
      \ ['top.u_core.u_fifo.o_full top.u_uart.i_hold', [[], []]],
      \ ['top.u_uart.i_hold', [[], []]],
      \ ['', [[], ['top.u_uart.i_hold']]]]
  let g:cavim_last_confirm_preview = []
  " Ports by name when not given; the names are recommended.
  call cavim#config_set({'test_selects': s:extra[0] + [-1], 'test_confirms': [1, 0],
        \ 'test_inputs': s:extra[1]})
  execute 'Connect ' . s:args
  call TEqual(g:cavim.test_selects, [-1], 'skip both instance pickers ' . s:args)
  call TEqual(g:cavim.test_confirms, [], 'reached preview ' . s:args)
  call TMatch(join(g:cavim_last_confirm_preview), '^Connect top\.u_core\.u_fifo\.o_full -> top\.u_uart\.i_hold ', 'route ' . s:args)
endfor
for [s:args, s:msg] in [
      \ ['top.u_core.u_fifo.i_clk top.u_uart.i_hold', 'not an output'],
      \ ['top.u_core.u_fifo.o_full top.u_uart.o_tx', 'not an input'],
      \ ['top.u_missing.o_full top.u_uart.i_hold', 'no instance'],
      \ ['top.u_core.u_fifo. top.u_uart.i_hold', 'invalid endpoint']]
  messages clear
  call cavim#config_set({'test_inputs': ['untouched']})
  execute 'Connect ' . s:args
  call TMatch(execute('messages'), s:msg, 'reject ' . s:args)
  call TEqual(g:cavim.test_inputs, ['untouched'], 'no editing prompts')
endfor
call cursor(6, 1)
messages clear
Connect uart
call TMatch(execute('messages'), 'not inside an instance', 'cursor outside')
call TTrue(!&modified, 'preview cancellation and errors leave source alone')
call TDone('test_connect_index')
