" The places a rename leaves to the user are a quickfix list, too.  A package's
" parameter is renamed in every branch that declares it.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('rename_places')
execute 'edit' fnameescape(s:dir . '/CFG.sv')
call TTrue(TWaitForServer(), 'server ready')
call setqflist([], ' ', {'title': 'mine', 'items': [{'filename': s:dir . '/LIB.sv', 'lnum': 1, 'text': 'x'}]})
call search('else\n\s*localparam \zsCNT_W')
let g:cavim.test_confirms = [1]
messages clear
LspRename CW
call TMatch(execute('messages'), 'see preview window, or :cfirst and :cn', 'says where they are')
call cavim#ui#close_preview()
call TEqual(filter(getbufline(bufnr('CFG.sv'), 1, '$'), 'v:val =~# "localparam"'),
      \ ['  localparam CW = 8;', '  localparam CW = 4;'], 'every branch of the package')
let s:qf = getqflist({'title': 1, 'items': 1})
call TEqual(s:qf.title, 'Cavim Rename', 'a quickfix list')
call TEqual(sort(map(copy(s:qf.items), 'fnamemodify(bufname(v:val.bufnr), ":t") . ":" . v:val.lnum . ":" . v:val.col')),
      \ ['TOP.sv:5:14', 'TOP.sv:6:10', 'def.vh:1:19'], 'every place, at the first such name of the line')
call TEqual(filter(copy(s:qf.items), 'empty(v:val.text)'), [], 'with its text')
cfirst
call TEqual(expand('<cword>'), 'CNT_W', ':cfirst stands on the old name')
silent colder
call TEqual(getqflist({'title': 1}).title, 'mine', 'the list there was is kept')
call TDone('test_rename_places')
