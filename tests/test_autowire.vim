" AutoWire — preview + apply.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('autowire')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 400m
call cursor(search('u_fifo', 'n'), 1)

" Outside the module nothing is looked at: not "nothing to add".
call append('$', '// after the module')
call cursor('$', 1)
let s:out = execute('CvAutoWire')
call TMatch(s:out, 'AutoWire: the cursor is in no module; put it into the one that lacks declarations', 'outside a module: said so')
call TFalse(s:out =~# 'nothing to add', 'and no claim about the module')
call cursor(search('u_fifo', 'n'), 1)

let s:ok = cavim#codeaction#autowire()
call TEqual(s:ok, 1, 'autowire applied changes')
let s:text = join(getline(1, '$'), "\n")
call TMatch(s:text, 'logic s_data_o;', 'declares s_data_o')
call TMatch(s:text, 'logic s_valid;', 'declares s_valid')
call TTrue(s:text !~# 'logic s_data;', 'does not declare input-only s_data')

" Running again must be a no-op (no duplicate declarations).
call cursor(search('u_fifo', 'n'), 1)
let s:ok2 = cavim#codeaction#autowire()
call TEqual(s:ok2, 0, 'second autowire does nothing')
call TTrue(index(getbufline(bufnr('CavimPreview'), 1, '$'), '  s_data  (nothing drives it yet)') > 0, 'but names the net that nothing drives: ' . string(getbufline(bufnr('CavimPreview'), 1, '$')))
call cavim#ui#close_preview()
execute 'buffer' s:dir . '/m_top.sv'
call append(search('u_fifo', 'n') - 1, '    logic s_data;')
call cursor(search('u_fifo', 'n'), 1)
call TMatch(execute('CvAutoWire'), 'AutoWire: nothing to add or update', 'and says so in the module')
call TEqual(len(filter(getline(1, '$'), 'v:val =~# "logic s_data_o;"')), 1, 'no duplicate declaration')

call TDone('test_autowire')
