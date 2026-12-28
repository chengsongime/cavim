" :LintAll — project-wide results in the quickfix list, including files that
" are not open; asks first only above
" lint_all_confirm_files source files.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('lint_all')
execute 'cd' fnameescape(s:dir)
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 300m
call TFalse(bufexists(s:dir . '/m_sub.sv'), 'm_sub.sv is not open')

call TEqual(cavim#lint#project_root(s:dir . '/m_top.sv'), s:dir, 'project root: the lazyverilog.toml directory')
call TEqual(cavim#lint#count_files(s:dir, 100), 2, 'two source files in the project')
call TEqual(cavim#lint#count_files(s:dir, 0), 1, 'counting stops past the limit')

" Default limit 2000: no question.
let g:cavim.test_confirms = []
unlet! g:cavim_last_confirm
LintAll
call TFalse(exists('g:cavim_last_confirm'), 'small project: LintAll does not ask')
let s:qf = getqflist({'title': 0, 'items': 0})
call TEqual(s:qf.title, 'Cavim LintAll', 'quickfix title')
let s:rows = map(copy(s:qf.items), 'bufname(v:val.bufnr) . ":" . v:val.lnum . ": " . v:val.text')
call TNote(join(s:rows, "\n"))
call TTrue(len(filter(copy(s:rows), 'v:val =~# "^m_top\\.sv:3: \\[naming\\] .*address"')) == 1, 'violation in the open file')
call TTrue(len(filter(copy(s:rows), 'v:val =~# "^m_sub\\.sv:3: \\[naming\\] .*data"')) == 1, 'violation in the unopened file')

" Jump into the unopened file.
let s:i = index(map(copy(s:qf.items), 'bufname(v:val.bufnr)'), 'm_sub.sv')
execute 'cc' (s:i + 1)
call TEqual([expand('%:t'), line('.')], ['m_sub.sv', 3], 'jump opens m_sub.sv at the line')

" Above the limit: ask; cancel leaves the list alone, accept runs.
call cavim#config_set({'lint_all_confirm_files': 1})
execute 'edit' s:dir . '/m_top.sv'
let s:nr = getqflist({'nr': '$'}).nr
call setqflist([], ' ', {'title': 'other'})
let g:cavim.test_confirms = [0]
LintAll
call TMatch(get(g:, 'cavim_last_confirm', ''), 'more than 1 source files', 'large project: LintAll asks')
call TEqual(getqflist({'title': 0}).title, 'other', 'cancel: no LintAll list')
call TMatch(execute('messages'), 'LintAll cancelled', 'cancel: told')
let g:cavim.test_confirms = [1]
LintAll
call TEqual(getqflist({'title': 0}).title, 'Cavim LintAll', 'accept: LintAll list')
call TEqual(len(getqflist()), len(s:qf.items), 'accept: same results')

" 0 turns the question off.
call cavim#config_set({'lint_all_confirm_files': 0})
let g:cavim.test_confirms = []
unlet! g:cavim_last_confirm
LintAll
call TFalse(exists('g:cavim_last_confirm'), 'lint_all_confirm_files = 0: never asks')

call TDone('test_lint_all')
