" Two edits of another file, both made from this one, are two undo steps there.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('unloaded')
let s:mid = s:dir . '/mid.sv'
let s:disk = readfile(s:mid)
execute 'edit' fnameescape(s:dir . '/leaf.sv')
call TTrue(TWaitForServer(), 'server ready')
call search('\<din\>')
LspRename vin
call cursor(1, 1)
call search('\<dout\>')
LspRename vout
execute 'edit' fnameescape(s:mid)
let s:one = map(copy(s:disk), 'substitute(v:val, "\\.din(", ".vin(", "")')
let s:two = map(copy(s:one), 'substitute(v:val, "\\.dout(", ".vout(", "")')
call TEqual(getline(1, '$'), s:two, 'both edits are there')
silent undo
call TEqual(getline(1, '$'), s:one, 'one undo takes back the second')
silent undo
call TEqual(getline(1, '$'), s:disk, 'the next one the first')
silent redo
silent redo
call TEqual(getline(1, '$'), s:two, 'and both can be redone')
let &g:undolevels = 500
call TEqual(&undolevels, 500, "'undolevels' is still the global one")
call TDone('test_undo_two_edits')
