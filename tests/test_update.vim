execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update')
let s:top = s:d . '/top.sv'
let s:shared = s:d . '/shared.sv'
let s:before = readfile(s:top)
let s:other = readfile(s:shared)
execute 'edit' fnameescape(s:d . '/unit.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 750m
call TEqual(cavim#cmdline#translate('cvupdate UNIT'), 'CvUpdate UNIT', 'lowercase')
function! s:cfg(picks, answers) abort
  call cavim#config_set({'test_selects': a:picks, 'test_confirms': a:answers})
endfunction
function! s:preview() abort
  return join(get(g:, 'cavim_last_confirm_preview', []),"\n")
endfunction
let s:ei = &eventignore
CvImpact UNIT
call TEqual(&eventignore,s:ei,"restore editor events")
call TEqual(len(getloclist(0,{'context':1}).context.affected),4,'all four paths are seen')
call s:cfg([4,0],[4,0])
lopen
CvUpdate
call TMatch(s:preview(), '@@', 'real diff')
call TEqual(readfile(s:top), s:before, 'cancel untouched')
call TFalse(bufloaded(s:top), 'cancel keeps parent unloaded')
call s:cfg([4,0],[3,1])
CvUpdate
let s:after = readfile(s:top)
let s:text = join(s:after,"\n")
call TMatch(s:text, 'wire signed \[11:0\] isp_result;', 'established prefix and width')
call TMatch(s:text, '\.in_result(isp_result)', 'new wire mapped')
call TMatch(s:text, '\.flush()', 'new input left open')
call TMatch(s:text, '/\* CV stale: \.old_port(old) \*/ /\* retain me \*/', 'obsolete expression and comment retained')
call TMatch(s:text, '/\* CV stale: \.REMOVED(3) \*/', 'stale override retained')
call TTrue(index(s:after, s:before[6]) >= 0,'manual concat and Chinese comment exact')
call TTrue(index(s:after, s:before[12]) >= 0,'other site unchanged')
call TEqual(count(s:text, '.dbg()'), 2, 'explicit opens')
call TEqual(readfile(s:shared),s:other,'unselected file unchanged')
call TEqual(getloclist(0,{'context':1}).context.affected,['TOP.U_0.U_LEAF','TOP.U_1.U_LEAF','TOP.U_B'],'report refreshed')
call s:cfg([],[1])
ConnectUndo
call TEqual(readfile(s:top),s:before,'undo parent')
call s:cfg([1,0],[1,0])
CvUpdate UNIT
call TMatch(g:cavim_last_confirm, 'TOP.U_1.U_LEAF', 'additional shared instance explicitly named')
call TEqual(readfile(s:top),s:before,'shared denial cancels all files')
call TEqual(readfile(s:shared),s:other,'shared definition untouched')
call s:cfg([1,0],[1,1])
CvUpdate UNIT
let s:all = join(readfile(s:top),"\n")
let s:leaf = join(readfile(s:shared),"\n")
call TMatch(s:all, '/\* CV stale: #(.OBSOLETE(4)) \*/', 'last obsolete parameter removed with hash')
call TMatch(s:all, '/\* CV stale: .gone(old) \*/', 'first stale binding')
call TMatch(s:all, '\.in_data(payload\[7:0\])', 'retained slice')
call TEqual(count(s:leaf, '.in_result()'),1,'shared source edited once')
call TEqual(count(s:leaf, '.dbg()'),1,'no unconditional duplicate')
call TMatch(s:leaf, '`ifdef KEEP_DEBUG\n        \.dbg(),\n`endif', 'inactive branch exact')
call TEqual(len(cavim#connect#last().files),2,'two files one undo')
call s:cfg([],[1])
ConnectUndo
call TEqual(readfile(s:top),s:before,'batch undo top')
call TEqual(readfile(s:shared),s:other,'batch undo shared')
call TDone('test_update')
