execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore
let s:dir = TCopyFixture('lint_all')
call cavim#config_set({'lint_baseline_dir': s:dir . '/.baseline'})
execute 'edit' fnameescape(s:dir . '/m_top.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 500m
let s:win = win_getid()
call TEqual(cavim#cmdline#translate('lintchanged lines'), 'LintChanged lines', 'alias')
call setqflist([], ' ', {'title': 'other'})
LintNew
call TMatch(execute('messages'), 'no baseline', 'missing baseline')
call TEqual(getqflist({'title':0}).title, 'other', 'failed lookup preserves quickfix')
messages clear
LintBaseline
call TMatch(execute('messages'), 'LintBaseline: saved with \d\+ finding(s) (naming=2); :cvlintnew', 'says that it is saved')
call TEqual(len(getqflist()), 2, 'complete baseline')
call TEqual(win_getid(), s:win, 'focus')
let s:files = glob(s:dir . '/.baseline/*.json', 0, 1)
call TEqual(len(s:files), 1, 'saved outside sources')
let s:file = s:files[0]
let s:old = readfile(s:file)
call append(1, '    // moved')
LintNew
call TEqual(getqflist(), [], 'line shift alone')
call TMatch(execute('messages'), 'new=0 existing=2 resolved=0', 'shift retained')
call setline(4, substitute(getline(4), 'address', 'renamed', ''))
LintNew all
call TEqual(len(getqflist()), 3, 'three statuses')
call TMatch(getqflist()[0].text, 'new/naming.*renamed', 'new')
call TMatch(getqflist()[1].text, 'existing/naming.*data', 'existing')
call TMatch(getqflist()[2].text, 'resolved/naming.*address', 'resolved')
LintNew naming
call TEqual(len(getqflist()), 1, 'default new')
call TEqual(getqflist()[0].lnum, 4, 'updated line')
LintNew existing
call TMatch(getqflist()[0].text, 'existing/naming.*data', 'unopened file')
LintNew resolved
call TEqual(getqflist()[0].lnum, 3, 'old line')
LintReport width
call TMatch(execute('messages'), 'LintReport: 0 shown, 2 current', 'empty category')
LintReport
call TEqual(len(getqflist()), 2, 'complete snapshot retained')
call TMatch(getqflist()[1].text, 'full/naming.*renamed', 'current only')
call cavim#config_set({'test_confirms': [0]})
LintBaseline
call TEqual(readfile(s:file), s:old, 'decline replacement')
call cavim#config_set({'lint_all_confirm_files': 1, 'test_confirms': [1,0]})
LintBaseline
call TEqual(readfile(s:file), s:old, 'cancel scan never writes empty baseline')
call cavim#config_set({'lint_all_confirm_files': 0, 'test_confirms': [1]})
LintBaseline
call TTrue(readfile(s:file) !=# s:old, 'approved replace')
LintNew
call TMatch(execute('messages'), 'new=0 existing=2 resolved=0', 'replaced')
let s:toml = s:dir . '/lazyverilog.toml'
call writefile(['[lint.style]', 'trailing_whitespace = true'], s:toml, 'a')
messages clear
LintNew
call TMatch(execute('messages'), 'no baseline', 'configuration isolated')
call writefile(readfile(s:toml)[:-3], s:toml)
call writefile(['{}'], s:file)
LintNew
call TMatch(execute('messages'), 'invalid baseline', 'bad baseline refused')
for [s:c,s:t,s:want] in [['[naming]','width','naming'],['[instance]','duplicate port','connection'],
      \ ['','implicit truncation','width'],['[statement]','inferred latch','synthesis'],
      \ ['[style]','spaces','style'],['[statement]','case missing default','functional'],
      \ ['','input port ''a_i'' is explicitly connected to nothing','connection']]
  call TEqual(cavim#lintdelta#category({'class':s:c,'text':s:t}), s:want, s:t)
endfor
let s:row = json_decode(s:old[0]).items[0]
let s:moved = extend(copy(s:row), {'lnum': 2})
let s:d = cavim#lintdelta#compare([s:row], [s:moved, s:row])
call TEqual(s:d.new, [s:moved], 'duplicate preserves exact match')
call TEqual(s:d.existing, [s:row], 'one match only')
call TEqual(cavim#lintdelta#compare([s:moved,s:row], [s:row]).resolved, [s:moved], 'duplicate removed')
call TDone('test_lint_delta')
