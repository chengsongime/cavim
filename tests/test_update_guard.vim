execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update')
let s:top = s:d . '/top.sv'
let s:shared = s:d . '/shared.sv'
let s:original = readfile(s:top)
execute 'edit' fnameescape(s:top)
call TTrue(TWaitForServer(),'server ready')
sleep 750m
" One that leaves open which ports an instance connects.
call append(1, '    UNIT U_MORE (`MORE_PORTS .clk(clk));')
call cavim#config_set({'test_selects':[1,0],'test_confirms':[1,1]})
CvUpdate UNIT
call TEqual(g:cavim.test_selects,[1,0],'it stops before the picker')
call TMatch(execute('messages'), 'incomplete design', 'diagnostic shown')
call TMatch(execute('messages'), "incomplete design, fix this error first: .*top.sv:2: unknown macro or compiler directive '`MORE_PORTS', nothing changed", 'and which one')
call TMatch(cavim#impact#why({'partial': v:true, 'limit': v:true, 'groups': []}), 'more instances or levels', 'a limit is not called an error')
call TEqual(cavim#impact#why({'partial': v:true, 'groups': []}), 'incomplete design, check diagnostics', 'no error to name')
call deletebufline(bufnr('%'),2)
call append(1,'    wire [11:0] isp_result; // occupied')
let s:before = getline(1,'$')
call cavim#config_set({'test_selects':[4,0],'test_confirms':[3,1]})
CvUpdate UNIT
let s:t = join(getline(1,'$'),"\n")
call TEqual(count(s:t,'isp_result'),1,'no existing wire reused')
call TMatch(s:t,'\.in_result()', 'unsafe wire left open')
call TEqual(readfile(s:top),s:original,'visible buffer unsaved')
call cavim#config_set({'test_confirms':[1]})
ConnectUndo
call TEqual(getline(1,'$'),s:before,'preserve prior edit')
let s:b = bufadd(s:shared)
call bufload(s:b)
call setbufvar(s:b,'&readonly',1)
call cavim#config_set({'test_selects':[1,0],'test_confirms':[1,1]})
CvUpdate UNIT
call TEqual(getline(1,'$'),s:before,'read-only aborts entire batch')
call TMatch(execute('messages'),'read-only file','readonly warning')
call TEqual(readfile(s:top),s:original,'no other files written')
call setbufvar(s:b,'&readonly',0)
call appendbufline(s:b,1,['    UNIT U_BRANCH (','`ifdef KEEP_DEBUG','        .dbg()','`endif','    );'])
let s:at = match(getbufline(s:b,1,'$'),'U_BRANCH')+1
let s:prior = getbufline(s:b,s:at,s:at+4)
call cavim#config_set({'test_selects':[1,0],'test_confirms':[1,1]})
messages clear
CvUpdate UNIT
call TMatch(execute('messages'),'1 instance(s) not updated: conditional first connection at TOP\.U_0\.U_BRANCH','no speculative comma before optional list')
let s:at = match(getbufline(s:b,1,'$'),'U_BRANCH')+1
call TEqual(getbufline(s:b,s:at,s:at+4),s:prior,'conditional instance intact')
call TMatch(join(getbufline(s:b,s:at+5,'$'),"\n"),'U_LEAF (.*\.flush()','the other one of its file is updated')
call TMatch(join(getline(1,'$'),"\n"),'\.flush()','and those of the other file')
call TDone('test_update_guard')
