execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('group_nested')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 750m
let s:before = getline(1,'$')
call cavim#config_set({'test_confirms':[1,1]})
ConnectGroup CHIP.U_FAB.U_FROM.U_CORE.U_TX.out CHIP.U_FAB.U_TO.U_RX.in link
let s:text = join(getline(1,'$'),"\n")
call TEqual(getline(1,3), s:before[:2], 'common ancestor untouched')
call TMatch(s:text, 'module FAB();\n    wire link_ready;', 'LCA wire')
call TEqual(count(s:text, '.link_valid(link_valid)'), 3, 'three crossings')
call TEqual(count(s:text, 'input wire link_ready'), 2, 'two source boundaries')
call TMatch(s:text, 'module FROM(\n    input wire link_ready', 'empty port list')
call TMatch(s:text, 'assign link_ready = old_ready;', 'tap reverse driver')
call TMatch(s:text, 'wire kept = old_ready;', 'original reverse load')
call TEqual(len(cavim#connect#last().files), 1, 'shared file edited once')
ConnectUndo
call TEqual(getline(1,'$'),s:before,'one undo')
call cavim#config_set({'test_confirms':[1,1]})
ExportGroup U_FAB.U_FROM.U_CORE.U_TX.out ext
let s:text = join(getline(1,'$'),"\n")
call TEqual(count(s:text, 'output wire ext_valid'), 4, 'four-level export')
call TEqual(count(s:text, 'input wire ext_ready'), 4, 'four-level reverse')
ConnectUndo
call TEqual(getline(1,'$'),s:before,'undo four levels')
call TDone('test_group_nested')
