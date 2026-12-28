" :ExportGroup and a cross-level :ConnectGroup refuse a module with
" several instances and say what to do; doing it works.  On connect_cores.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('connect_cores')
execute 'edit' fnameescape(s:dir . '/core.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:core = getline(1, '$')
function! s:run(command, confirms) abort
  call cavim#config_set({'test_confirms': copy(a:confirms), 'test_selects': []})
  messages clear
  execute a:command
  return execute('messages')
endfunction

let s:msg = s:run('ExportGroup u_wrap.u_src.o ex', [])
call TMatch(s:msg, 'exactly one elaborated instance (core has 2, first top\.g_cores\[0\]\.u_core)', 'export: refused')
call TMatch(s:msg, 'New ports would go to every instance of core\.', 'export: why')
call TMatch(s:msg, 'set top = "core" in \[design\] of lazyverilog\.toml', 'export: what to do')
let s:msg = s:run('ConnectGroup u_wrap.u_src.o u_dst.i cn', [])
call TMatch(s:msg, 'every instance of core\. Single ports can be connected with :CvConnect\.', 'route: single ports')
" A module above that has two of the shared one below it.
execute 'edit' fnameescape(s:dir . '/top.sv')
call append(5, ['    core u_one (.clk (clk));', '    core u_two (.clk (clk));'])
let s:msg = s:run('ExportGroup u_one.u_dst.i ex', [])
call TMatch(s:msg, 'set top = "top" .* (top must have only one core below it)', 'other module: when it helps')
silent edit!

split `=s:dir . '/lazyverilog.toml'`
silent %s/^top = .*/top = "core"/
silent write
close
execute 'edit' fnameescape(s:dir . '/core.sv')
for s:i in range(100)
  let s:msg = s:run('ExportGroup u_wrap.u_src.o ex', [1])
  if s:msg !~# 'exactly one'
    break
  endif
  sleep 100m
endfor
call TMatch(join(getline(1, '$'), "\n"), 'output logic \[7:0\] ex_data', 'the advice works')
call s:run('ConnectUndo', [1])
call TEqual(getline(1, '$'), s:core, 'undone')
call TDone('test_group_several')
