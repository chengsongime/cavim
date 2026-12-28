" A file that is to change, is not open and has `ifdef is checked
" against its text on disk, for :ExportGroup and :Connect with + New port.
" With the macro of the file defined or not, the inactive branch is known.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('closed_ifdef')
let s:names = ['leaf', 'mid', 'sink', 'top']
let s:orig = {}
for s:f in s:names
  let s:orig[s:f] = readfile(s:dir . '/' . s:f . '.sv')
endfor

function! s:run(command, confirms, ...) abort
  call cavim#config_set({'test_confirms': copy(a:confirms), 'test_selects': a:0 ? copy(a:1) : [],
        \ 'test_inputs': a:0 > 1 ? copy(a:2) : []})
  messages clear
  execute a:command
  return execute('messages')
endfunction

function! s:compile(tag) abort
  silent! wall
  if executable('iverilog')
    for l:d in ['', '-DFAST ']
      let l:out = systemlist('cd ' . shellescape(s:dir) . ' && iverilog -g2012 -Wall ' . l:d . '-s TOP -o /dev/null leaf.sv mid.sv sink.sv top.sv')
      call TEqual(filter(l:out, 'v:val =~# "error\\|implicit"'), [], a:tag . ': compiles ' . l:d)
    endfor
  endif
endfunction

execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
call search('U_MID')
call TFalse(bufloaded(s:dir . '/mid.sv'), 'mid.sv is not open')
let s:msg = s:run('ExportGroup U_MID.U_LEAF.dbg xq', [1])
call TTrue(s:msg !~# 'cannot verify', 'export: no complaint')
call TMatch(join(readfile(s:dir . '/top.sv'), "\n") . join(getline(1, '$'), "\n"), 'output wire xq_flag', 'export: port of TOP')
call TMatch(join(getbufline(bufnr(s:dir . '/mid.sv'), 1, '$'), "\n"), 'output wire xq_flag', 'export: port of MID')
call s:compile('export')
call s:run('ConnectUndo', [1])
silent wall
for s:f in s:names
  call TEqual(readfile(s:dir . '/' . s:f . '.sv'), s:orig[s:f], 'export: ' . s:f . '.sv undone')
endfor

execute 'bwipeout!' bufnr(s:dir . '/mid.sv')
call TFalse(bufloaded(s:dir . '/sink.sv'), 'sink.sv is not open')
let s:msg = s:run('Connect TOP.U_MID.U_LEAF.dbg_flag SINK', [1, 1], [1], ['dbg_i'])
call TTrue(s:msg !~# 'cannot verify', 'connect: no complaint')
call TMatch(s:msg, 'Connect: applied', 'connect: applied')
silent! wall
call TMatch(join(readfile(s:dir . '/sink.sv'), "\n"), 'input logic dbg_i', 'connect: new port of SINK')
call s:compile('connect')
call TDone('test_closed_ifdef')
