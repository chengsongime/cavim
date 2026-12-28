" :Lint — server command result -> quickfix list.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')

let s:dir = TCopyFixture('lint')
execute 'cd' fnameescape(s:dir)
" a clean file (ports match the naming rules) for the empty result
call writefile(['module m_clean(', '    input  logic i_clk,', '    output logic o_out', ');',
      \ '    assign o_out = i_clk;', 'endmodule'], s:dir . '/m_clean.sv')
execute 'edit' s:dir . '/m_top.sv'
call TTrue(TWaitForServer(), 'server ready')
sleep 300m

let s:uri = cavim#lsp#buffer_uri()
let s:res = cavim#lsp#execute('lazyverilog.lint', [s:uri])
call TTrue(s:res.ok, 'lint command ok')
let s:items = cavim#lint#decode(s:res.result, expand('%:p'))
call TEqual(len(s:items), 1, 'one violation in fixture')
call TEqual(s:items[0].class, '[naming]', 'violation class')
call TEqual(s:items[0].type, 'I', 'hint mapped to I')
call TEqual(s:items[0].lnum, 3, 'violation line')
call TMatch(s:items[0].text, "input port 'address' does not match", 'violation text')

" --- an unrelated list first, for list switching -----------------------------------
silent vimgrep /assign/j %
call TEqual(getqflist({'nr': '$'}).nr, 1, 'one list (vimgrep)')
let s:src = win_getid()

Lint
let s:qf = getqflist({'title': 0, 'items': 0, 'nr': 0, 'winid': 0})
call TEqual(s:qf.title, 'Cavim Lint', 'quickfix title')
call TEqual(s:qf.nr, 2, 'Lint added a list after the vimgrep one')
call TEqual(len(s:qf.items), 1, 'one quickfix entry')
call TEqual([bufname(s:qf.items[0].bufnr), s:qf.items[0].lnum, s:qf.items[0].col, s:qf.items[0].type],
      \ ['m_top.sv', 3, 18, 'I'], 'entry: file relative to the cwd, line, column, type')
call TMatch(s:qf.items[0].text, "^\\[naming\\] input port 'address' does not match", 'class prefix kept')
call TTrue(s:qf.winid > 0, 'quickfix window open')
call TEqual(win_getid(), s:src, 'focus stays in the source window')
call TEqual(win_id2win(s:qf.winid), winnr('$'), 'quickfix window is the last (bottom) window')
call TEqual(winwidth(s:qf.winid), &columns, 'quickfix window full width')
call TMatch(getbufline(winbufnr(s:qf.winid), 1)[0], '^m_top\.sv|3 col 18 info| \[naming\] input port',
      \ 'quickfix line shows the relative path')

" jump: exact line and column
wincmd p
enew
cc 1
call TEqual([expand('%:t'), line('.'), col('.')], ['m_top.sv', 3, 18], 'cc jumps to file, line, column')

" Lint again: the newest list is ours, it is replaced, not stacked
Lint
call TEqual(getqflist({'nr': '$'}).nr, 2, 'Lint again replaces its list')
colder
call TMatch(getqflist({'title': 0}).title, 'vimgrep', ':colder reaches the vimgrep list')
cnewer
call TEqual(getqflist({'title': 0}).title, 'Cavim Lint', ':cnewer back to the Lint list')

" From an older list, Lint replaces the newest (ours) and makes it current.
colder
Lint
call TEqual([getqflist({'nr': '$'}).nr, getqflist({'nr': 0}).nr], [2, 2], 'Lint from :colder: list 2 current')

" empty result: our list is cleared and closed, no new list
execute 'edit' s:dir . '/m_clean.sv'
sleep 500m
Lint
call TEqual(getqflist({'nr': '$'}).nr, 2, 'empty result: no list added')
call TEqual(getqflist({'nr': 2, 'items': 0}).items, [], 'empty result: stale entries cleared')
call TEqual(getqflist({'winid': 0}).winid, 0, 'empty result: quickfix window closed')
call TMatch(execute('messages'), 'Lint: no violations found', 'empty result: told')

call TDone('test_lint')
