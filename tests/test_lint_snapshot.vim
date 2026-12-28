" Exercise the first request and immediate re-runs, before the background
" compiler has had time to publish diagnostics for the next generation.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:first = TCopyFixture('lint')
let s:second = TCopyFixture('lint_all')
call writefile(['','[compilation]', 'background_compilation = true'], s:first . '/lazyverilog.toml', 'a')
call writefile(['module m_top(input logic [15:0] i_data, output logic [3:0] o_data);',
      \ '    assign o_data = i_data;', 'endmodule'], s:first . '/m_top.sv')
call cavim#config_set({'lint_baseline_dir': s:first . '/.baselines'})
execute 'edit' fnameescape(s:second . '/m_top.sv')
call TTrue(TWaitForServer(), 'second server')
sleep 400m
execute 'edit' fnameescape(s:first . '/m_top.sv')
call TTrue(TWaitForServer(), 'first server')
LintBaseline
call TEqual(len(getqflist()), 1, 'only selected compilation group')
call TMatch(getqflist()[0].text, 'baseline/width', 'first snapshot includes semantic diagnostics')
call setline(2, '    assign o_data = i_data[3:0];')
LintNew resolved
call TEqual(len(getqflist()), 1, 'semantic fix immediately visible')
call TMatch(getqflist()[0].text, 'resolved/width', 'historical warning')
call setline(2, '    assign o_data = i_data;')
LintNew existing
call TMatch(getqflist()[0].text, 'existing/width', 'restored width immediately visible')
execute 'edit' fnameescape(s:second . '/m_top.sv')
messages clear
LintNew
call TMatch(execute('messages'), 'no baseline', 'project isolation')
LintBaseline
call TEqual(len(getqflist()), 2, 'background off keeps lint rules and excludes other projects')
call TDone('test_lint_snapshot')
