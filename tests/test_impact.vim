" Read-only instance impact, with generated parents and per-instance overrides.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('impact')
let s:fifo = s:dir . '/fifo.sv'
let s:top = s:dir . '/top.sv'
let s:original = readfile(s:fifo)
let s:parent = readfile(s:top)
execute 'edit' fnameescape(s:fifo)
call TTrue(TWaitForServer(), 'server ready')
sleep 700m
function! s:context() abort
  return getloclist(0, {'context': 1}).context
endfunction
function! s:rows() abort
  return map(getloclist(0), 'v:val.text')
endfunction
function! s:matches(pattern) abort
  return filter(s:rows(), 'v:val =~# a:pattern')
endfunction
call setqflist([{'text': 'keep project diagnostics'}])
call TEqual(cavim#cmdline#translate('cvimpact! FIFO'), 'CvImpact! FIFO', 'lowercase command')
call cursor(5,1)
CvImpact
call TEqual(s:context().total, 32, 'all live instances, no inactive generate')
call TEqual(s:rows(), [], 'explicit opens are intentional')
let s:win = win_getid()
call setline(2, '    parameter int WIDTH = 12,')
let s:tick = b:changedtick
CvImpact FIFO
call TEqual(s:context().mode, 'disk', 'unsaved vs disk')
call TEqual(s:context().affected, ['TOP.U_DEFAULT'], '31 overridden widths unaffected')
call TEqual(len(s:matches('PARAM  WIDTH 8 -> 12')), 1, 'effective parameter changed')
call TEqual(len(s:matches('WIDTH  wr_data 8 -> 12 bits')), 1, 'effective formal changed')
call TEqual(len(s:matches('WIDTH MISMATCH  wr_data formal 12, actual 8')), 1, 'actual before conversion')
call TEqual(win_getid(), s:win, 'source window stays active')
call TEqual(b:changedtick, s:tick, 'no edit')
call TEqual(readfile(s:fifo), s:original, 'unsaved child stays unsaved')
call TEqual(getqflist()[0].text, 'keep project diagnostics', 'quickfix unchanged')
let s:rows = s:rows()
CvImpact FIFO
call TEqual(s:rows(), s:rows, 'repeat stable')
let s:i = match(s:rows(), 'WIDTH MISMATCH')
execute 'll ' . (s:i + 1)
call TEqual([expand('%:t'), line('.')], ['top.sv', 6], 'jump to actual mapping')
lclose
execute 'buffer' bufnr(s:fifo)
call setline(2, s:original[1])
CvImpact! FIFO
call TMatch(execute('messages'), 'baseline saved for 32 instances', 'session snapshot')
call setline(3, '    parameter int ID = 0')
call setline(6, '    output logic wr_valid,')
call setline(7, '    input logic flush,')
silent write
CvImpact FIFO
call TEqual(s:context().mode, 'snapshot', 'baseline survives save')
call TEqual(len(s:context().affected), 32, 'every affected instance')
call TEqual(len(s:matches('DIRECTION  wr_valid input -> output')), 32, 'direction comparison')
call TEqual(len(s:matches('STALE PORT  \.wr_ready')), 32, 'removed named bindings')
call TEqual(len(s:matches('MISSING ADDED PORT  flush')), 32, 'new missing input')
call TEqual(len(s:matches('STALE PARAM  \.TAG')), 31, 'stale named override')
call TEqual(len(s:matches('REMOVED PARAM  TAG')), 1, 'removed non-overridden parameter')
call TEqual(len(s:matches('ADDED PARAM  ID')), 32, 'added parameter')
call TEqual(len(s:matches('TOP.bank\[31\].U_FIFO .*\.TAG')), 1, 'full generated path')
call TEqual(len(s:matches('U_DEAD')), 0, 'inactive instance excluded')
call TEqual(readfile(s:top), s:parent, 'parent unchanged on disk')
call TEqual(getbufline(bufnr(s:top), 1, '$'), s:parent, 'parent buffer unchanged')
let s:i = match(s:rows(), 'STALE PARAM')
execute 'll ' . (s:i + 1)
call TEqual([expand('%:t'), line('.')], ['top.sv', 16], 'jump to parameter override')
lclose
CvImpact DOES_NOT_EXIST
call TMatch(execute('messages'), 'module not found', 'unknown target is not a clean report')
call TDone('test_impact')
