execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('wave')
execute 'edit' fnameescape(s:dir . '/leaf.sv')
call TTrue(TWaitForServer(), 'ready')
sleep 600m
call TEqual(cavim#cmdline#translate('cvwave flag'), 'CvWave flag', 'alias')
call search('flag')
let s:pos = getpos('.')
call cavim#config_set({'test_selects': [-1]})
call TEqual(cavim#wave#target(''), {}, 'cancel')
call TEqual(g:cavim_last_select, ['TOP.U_A','TOP.U_B','TOP.lanes[1].U_LEAF','TOP.lanes[2].U_LEAF'], 'elaborated choices')
call cavim#config_set({'test_selects': [1]})
call TEqual(cavim#wave#target(''), {'scope':'/TOP/U_B', 'signal':'flag', 'instance':'TOP.U_B','local':1}, 'case and selection')
call cavim#config_set({'eda': {'wave_scope': {'TOP':'/tb/dut'}}})
let s:target = cavim#wave#target('TOP.lanes[2].U_LEAF.data[3:1]')
call TEqual(s:target.scope, '/tb/dut/lanes[2]/U_LEAF', 'replace only root')
call TEqual(s:target.signal, 'data[3:1]', 'part select')
call TEqual(cavim#wave#target('TOP.clk').scope, '/tb/dut', 'top signal')
call cavim#instpath#remember(win_getid(), bufnr('%'), 'LEAF', 'TOP.lanes[1].U_LEAF')
call TEqual(cavim#wave#target('data').scope, '/tb/dut/lanes[1]/U_LEAF', 'tree context')
call search('data\[0\]')
call TEqual(cavim#wave#target('').signal, 'data[0]', 'literal select under cursor')
call setpos('.',s:pos)
call TEqual(cavim#wave#target('TOP.U_B.data[7]').scope, '/tb/dut/U_B', 'explicit path overrides window')
function! s:bad(arg, reason) abort
  let l:msg = ''
  try
    call cavim#wave#target(a:arg)
  catch /^Wave:/
    let l:msg = v:exception
  endtry
  call TMatch(l:msg, a:reason, a:arg)
endfunction
call s:bad('TOP.U_MISSING.flag', 'instance not found')
call s:bad('TOP.lanes[0].U_LEAF.flag', 'instance not found')
call s:bad('LEAF.flag', 'unknown or ambiguous')
call s:bad('TOP.U_A.data[exec]', 'select a signal')
call s:bad('TOP.U_A}.data', 'invalid instance')
call s:bad("TOP.U_A.flag\nexit", 'select a signal')
call cavim#instpath#remember(win_getid(), bufnr('%'), 'LEAF', 'TOP')
call s:bad('data', 'instance not found')
call cavim#config_set({'eda': {'wave_scope': {'TOP':'/tb/dut};exit;#'}}})
call s:bad('TOP.U_A.data', 'invalid eda.wave_scope')
CvWave
call TMatch(execute('messages'), 'start :Verdi -ssf', 'no session')
let s:root = cavim#eda#project().root
call mkdir(s:root . '/sim', 'p')
call writefile([], s:root . '/old.fsdb')
call writefile([], s:root . '/sim/TB_TOP.fsdb')
call system('touch -d "1 hour ago" ' . shellescape(s:root . '/old.fsdb'))
CvWave
call TMatch(execute('1messages'), 'start :Verdi -ssf \S*sim/TB_TOP.fsdb first', 'names the waves written last')
call TEqual(getpos('.'), s:pos, 'cursor unchanged')
call TFalse(&modified, 'RTL unchanged')
let s:other = TCopyFixture('wave')
execute 'edit' fnameescape(s:other . '/leaf.sv')
call TTrue(TWaitForServer(), 'same top in a second project')
sleep 600m
call cavim#config_set({'eda': {'wave_scope': {}}, 'test_selects': [0]})
call TEqual(cavim#wave#target('flag').instance, 'TOP.U_A', 'project-specific duplicate top')
call TEqual(len(g:cavim_last_select), 4, 'only current project instances')
execute 'edit' fnameescape(s:other . '/top.sv')
call search('\.clk(')
normal! l
" Never the net of the same name out here: the port of the instance.
let s:target = cavim#wave#target('')
call TEqual([s:target.scope, s:target.signal], ['/TOP/U_A', 'clk'], 'a named port is the one of its instance')
call setline('.', substitute(getline('.'), '\.clk(', '.nope(', ''))
call s:bad('', 'qualified name')
call TDone('test_wave')
