" :Connect inside and out of a module that is used with other parameters: the
" new ports and wires keep the module's own parameters, and a number that is
" right in one instance only is asked about.  Fixture connect_param.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore noswapfile

let s:dir = TCopyFixture('connect_param')
execute 'edit' s:dir . '/top.sv'
let s:before = getline(1, '$')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(200)
  call cavim#index#invalidate()
  let s:idx = cavim#index#get(cavim#lsp#buffer_uri(), [])
  if !empty(filter(copy(get(s:idx, 'instances', [])), 'v:val.hierarchical_path ==# "top.u_lane1.u_cons"')) && !get(s:idx, 'parsing', 0)
    break
  endif
  sleep 100m
endfor

function! s:connect(route, confirms) abort
  call cavim#config_set({'test_selects': [], 'test_confirms': a:confirms, 'test_inputs': []})
  let g:cavim_last_confirm = ''
  messages clear
  execute 'Connect' a:route
  return execute('messages')
endfunction

function! s:compile(tag) abort
  silent! wall
  if !executable('iverilog')
    call TNote(a:tag . ': compile check SKIPPED (no iverilog)')
    return
  endif
  let l:out = systemlist('cd ' . shellescape(s:dir) . ' && iverilog -g2012 -Wall -s top -o /dev/null top.sv')
  call TEqual(filter(l:out, 'v:val =~# "error\\|implicit\\|expects"'), [], a:tag . ': compiles')
endfunction

function! s:undo(tag) abort
  call cavim#config_set({'test_confirms': [1]})
  ConnectUndo
  silent! wall
  call TEqual(getline(1, '$'), s:before, a:tag . ': undone')
endfunction

" An expression with parentheses in the range is no missing edit.
call TMatch(s:connect('top.u_lane0.u_prod.dat top.u_lane0.u_cons.dat', [1]), 'Connect: applied', 'wire: applied')
let s:t = join(getline(1, '$'), "\n")
call TMatch(s:t, '  logic \[(A \* B)-1:0\] prod_dat;' . "\n  prod #", 'wire: the parameters of lane')
call s:compile('wire')
call s:undo('wire')

" u_lane0 is 16 bits wide, u_lane1 32.
call TMatch(s:connect('top.u_lane0.u_prod.dat top.u_lane1.u_cons.dat', [1, 1]), 'Connect: applied', 'ports: applied')
let s:t = join(getline(1, '$'), "\n")
call TMatch(s:t, 'output logic \[(A \* B)-1:0\] prod_dat,', 'ports: the output has the parameters of lane')
call TMatch(s:t, 'input  logic \[15:0\] *prod_dat_in', 'ports: the input is as wide as its driver')
call TMatch(s:t, '  logic \[15:0\] prod_dat;' . "\n  lane #", 'ports: a number in top')
call s:undo('ports')

" No spelling with parameters for two packed dimensions: asked, default Cancel.
call s:connect('top.u_lane0.u_prod.two top.u_lane0.u_cons.two', [2])
call TMatch(g:cavim_last_confirm, 'MISMATCH: the new prod_two in lane is logic \[1:0\]\[15:0\] as top\.u_lane0\.u_prod\.two, but top\.u_lane1\.u_prod\.two is logic \[1:0\]\[31:0\]', 'two dimensions: asked')
call TEqual(getline(1, '$'), s:before, 'two dimensions: Cancel changes nothing')

call TDone('test_connect_param')
