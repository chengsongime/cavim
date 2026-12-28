" With [design].top set, impact analysis elaborates that top alone, so a
" module in the filelist that nothing instantiates adds no instances.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('impact_top')
execute 'edit' fnameescape(s:dir . '/fifo.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 700m
let s:r = cavim#lsp#execute('lazyverilog.interfaceImpact', [cavim#lsp#buffer_uri(), 'FIFO', 0])
call TTrue(s:r.ok && type(s:r.result) == v:t_dict, 'impact answered')
let s:paths = map(copy(get(get(s:r.result, 'current', {}), 'instances', [])), 'get(v:val, "path", "")')
call TEqual(s:paths, ['CHIP.U_USED'], 'only the instance under [design].top')
CvImpact FIFO
call TEqual(getloclist(0, {'context': 1}).context.total, 1, 'CvImpact counts one instance')
call TDone('test_impact_top')
