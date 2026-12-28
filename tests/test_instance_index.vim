" Project instance index: Connect takes its instances
" from one lazyverilog.instanceIndex answer, kept until an edit, a write or
" a config change; a single instance in a complete index is taken without a
" picker; the ends can be full paths or the port connection under the
" cursor.  connect_keep design: fifo.o_full in top.u_core.u_fifo to
" uart.i_hold in top.u_uart.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore

let s:dir = TCopyFixture('connect_keep')
execute 'edit' s:dir . '/top.sv'
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(200)
  let s:r = cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri(), 'lazy'])
  let s:mods = s:r.ok && type(s:r.result) == v:t_dict ? get(s:r.result, 'modules', {}) : {}
  if len(filter(['top', 'core', 'fifo', 'uart'], 'has_key(s:mods, v:val)')) == 4
    break
  endif
  sleep 100m
endfor

" ---- an unchanged buffer is already parsed: no wait (it waited 3 s) ----------
let s:t = reltime()
call TTrue(cavim#lsp#wait_parsed(bufnr('%')), 'unchanged buffer: parsed')
call TTrue(reltimefloat(reltime(s:t)) < 0.5, 'unchanged buffer: no wait (' . reltimestr(reltime(s:t)) . ' s)')
let s:seq = get(b:, 'LspDiagsSeq', 0)
call append(0, '// waits for the server')
call TTrue(cavim#lsp#wait_parsed(bufnr('%')), 'after an edit: parsed')
call TTrue(get(b:, 'LspDiagsSeq', 0) > s:seq, 'after an edit: new diagnostics waited for')
silent undo
call cavim#lsp#wait_parsed(bufnr('%'))

" ---- the index itself ----------------------------------------------------------
let s:idx = cavim#index#get(cavim#lsp#buffer_uri(), [])
call TEqual([s:idx.complete, s:idx.unresolved], [v:true, []], 'complete, nothing unresolved')
let s:fifo = filter(copy(s:idx.instances), 'v:val.module_name ==# "fifo"')
call TEqual(len(s:fifo), 1, 'one fifo')
call TEqual([s:fifo[0].hierarchical_path, s:fifo[0].parent_path, s:fifo[0].parent_module, s:fifo[0].modules],
      \ ['top.u_core.u_fifo', 'top.u_core', 'core', ['top', 'core', 'fifo']], 'path, parent, module chain')
call TMatch(s:fifo[0].file_uri, '/core\.sv$', 'file of the instance text')
call TEqual(readfile(s:dir . '/core.sv')[s:fifo[0].line - 1], '    fifo u_fifo (', 'line of the instance')

" ---- cold and warm: one request, then none until something changes ----------------
call cavim#index#invalidate()
call cavim#index#reset_stats()
call cavim#config_set({'test_selects': [], 'test_confirms': [], 'test_inputs': []})
messages clear
call cavim#connect#start('fifo', 'uart')
call TEqual(cavim#index#stats(), {'requests': 1, 'hits': 0}, 'cold: one index request')
call TMatch(execute('messages'), 'Connect: source top\.u_core\.u_fifo (the only fifo instance)',
      \ 'single instance in a complete index taken without a picker')
call TFalse(exists('g:cavim_last_select_prompt') && g:cavim_last_select_prompt =~# 'Select fifo',
      \ 'no picker for fifo')
call cavim#connect#start('fifo', 'uart')
call TEqual(cavim#index#stats(), {'requests': 1, 'hits': 1}, 'warm: from the cache')
call append(0, '// edit')
call cavim#connect#start('fifo', 'uart')
call TEqual(cavim#index#stats().requests, 2, 'after an edit: asked again')
silent undo
call cavim#connect#start('fifo', 'uart')
call TEqual(cavim#index#stats().requests, 3, 'undo is a change too')
call cavim#connect#start('fifo', 'uart')
call TEqual(cavim#index#stats().requests, 3, 'and then cached again')
" (The server re-reads the project after these; the cache is checked directly.)
let s:uri = cavim#lsp#buffer_uri()
execute 'doautocmd BufWritePost ' . fnameescape(s:dir . '/lazyverilog.toml')
" An answer given while the project is still being read is not kept: wait for
" the last one of those, asking past the cache.
for s:i in range(100)
  let s:r = cavim#lsp#execute('lazyverilog.instanceIndex', [s:uri, "fifo\nuart"])
  if s:r.ok && type(s:r.result) == v:t_dict && !get(s:r.result, 'parsing', 0)
    break
  endif
  sleep 100m
endfor
call cavim#index#get(s:uri, ['fifo', 'uart'])
call TEqual(cavim#index#stats().requests, 4, 'config written: asked again')
call cavim#index#get(s:uri, ['fifo', 'uart'])
call TEqual(cavim#index#stats().requests, 4, 'then cached')
CvRescan
call cavim#index#get(s:uri, ['fifo', 'uart'])
call TEqual(cavim#index#stats().requests, 5, ':CvRescan: asked again')
call TWaitForServer()

" ---- full paths: no instance or port question ---------------------------------------
" Replace i_hold's 1'b0, e to rename the recommended names, replace, apply.
call cavim#config_set({'test_selects': [], 'test_confirms': [1, 2, 1, 1],
      \ 'test_inputs': ['w_hold', 'o_hold']})
messages clear
Connect top.u_core.u_fifo.o_full top.u_uart.i_hold
call TEqual([g:cavim.test_inputs, g:cavim.test_confirms], [[], []], 'paths: only names asked')
call TMatch(execute('messages'), 'Connect: applied', 'paths: applied')
call TMatch(join(getline(1, '$'), "\n"), '\.i_hold\s*(w_hold)', 'paths: connected')
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call TEqual(readfile(s:dir . '/top.sv'), getline(1, '$'), 'paths: undone')
silent write

messages clear
Connect top.u_core.u_nope.o_full top.u_uart.i_hold
call TMatch(execute('messages'), "Connect: no instance 'top\\.u_core\\.u_nope'", 'unknown path reported')
messages clear
Connect top.u_core.u_fifo.i_push top.u_uart.i_hold
call TMatch(execute('messages'), "Connect: 'i_push' is not an output of fifo", 'wrong direction reported')

" ---- from the port connection under the cursor --------------------------------------
execute 'edit' s:dir . '/core.sv'
call search('\.o_full')
call cavim#config_set({'test_selects': [], 'test_confirms': [1, 2, 1, 1],
      \ 'test_inputs': ['w_hold2', 'o_hold2']})
messages clear
Connect top.u_uart.i_hold
call TEqual([g:cavim.test_inputs, g:cavim.test_confirms], [[], []], 'cursor: only names asked')
let s:msgs = execute('messages')
call TMatch(s:msgs, 'Connect: source top\.u_core\.u_fifo (the only fifo instance)', 'cursor: instance found')
call TMatch(s:msgs, 'Connect route: top\.u_core\.u_fifo\.o_full -> top\.u_uart\.i_hold', 'cursor: port under the cursor')
call TMatch(s:msgs, 'Connect: applied', 'cursor: applied')
call cavim#config_set({'test_confirms': [1]})
ConnectUndo
call cursor(1, 1)
messages clear
Connect top.u_uart.i_hold
call TMatch(execute('messages'), 'Connect: the cursor is not inside an instance of module core', 'cursor outside an instance')

" ---- several instances: still a picker -----------------------------------------------
let s:d2 = TCopyFixture('connect')
execute 'edit' s:d2 . '/m_top.sv'
call cavim#lsp#wait_parsed(bufnr('%'))
" The other files of the project are indexed after this one.
for s:i in range(200)
  let s:r = cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri(), 'lazy'])
  if s:r.ok && type(s:r.result) == v:t_dict && has_key(get(s:r.result, 'modules', {}), 'm_leaf')
    break
  endif
  sleep 100m
endfor
call cavim#config_set({'test_selects': [-1], 'test_confirms': [], 'test_inputs': []})
call cavim#connect#start('m_leaf', 'm_leaf')
call TEqual(get(g:, 'cavim_last_select', []), ['u_leaf  (m_top.u_mid_a.u_leaf)', 'u_leaf  (m_top.u_mid_b.u_leaf)'],
      \ 'two instances: picker with both paths')

call TDone('test_instance_index')
