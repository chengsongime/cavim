" :cvconnectexport takes a connection that AutoInst wrote and nobody filled in,
" .link_up (link_up) with no link_up anywhere, for an open one.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile columns=120
let s:dir = TCopyFixture('group_link')
execute 'edit' fnameescape(s:dir . '/c2c_top.sv')
call TTrue(TWaitForServer(), 'server ready')
let s:before = getline(1, '$')

function! s:run(command, confirms, selects) abort
  call cavim#config_set({'test_confirms': copy(a:confirms), 'test_selects': copy(a:selects)})
  let g:cavim_last_confirm_preview = []
  messages clear
  execute a:command
  return join(g:cavim_last_confirm_preview, "\n")
endfunction

function! s:undo(what) abort
  call s:run('ConnectUndo', [1], [])
  call TEqual(getline(1, '$'), s:before, a:what . ': undone')
endfunction

function! s:compiles(what) abort
  silent write
  for l:tool in filter(['slang', 'verilator'], 'executable(v:val)')[:0]
    let l:out = system('cd ' . shellescape(s:dir) . ' && ' . {'slang': 'slang --top SYS_TOP',
          \ 'verilator': 'verilator --lint-only -Wno-fatal --top-module SYS_TOP'}[l:tool] . ' c2c_pkg.sv link_rx.sv c2c_top.sv sys_top.sv')
    call TEqual(v:shell_error, 0, a:what . ': compiles with ' . l:tool . (v:shell_error ? ': ' . l:out : ''))
  endfor
endfunction

" Under the name that AutoInst gave, and under another one.
for s:name in ['link', 'rx']
  let s:preview = s:run('ExportGroup U_LINK_RX.link ' . s:name, [1], [])
  call TMatch(s:preview, '2/2 selected, 0 conflicts', s:name . ': nothing is in the way')
  call TEqual(getline(1, '$'), [
        \ 'module C2C_TOP (',
        \ '    input  logic clk,',
        \ '    output logic [7:0] ' . s:name . '_err_cnt,',
        \ '    output logic ' . s:name . '_up',
        \ ');'] + s:before[3:7] + [
        \ '        .link_up      (' . s:name . '_up),',
        \ '        .link_err_cnt (' . s:name . '_err_cnt)'] + s:before[10:], s:name . ': the module after it')
  call s:undo(s:name)
endfor

" A name that something reads is a connection.
call append(3, '    wire seen = link_up;')
let s:used = getline(1, '$')
let s:preview = s:run('ExportGroup U_LINK_RX.link link', [1], [])
call TMatch(s:preview, 'link_up.*name in use', 'a net that is read is not free')
call TEqual(getline(1, '$'), s:used, 'and stays')
let s:preview = s:run('ExportGroup U_LINK_RX.link rx', [1], [])
call TMatch(s:preview, 'unsafe existing driver: link_up', 'nor is it replaced')
call TEqual(getline(1, '$'), s:used, 'and stays again')
call deletebufline(bufnr('%'), 4)

" Without implicit nets the same.
call append(0, '`default_nettype none')
let s:none = getline(1, '$')
let s:preview = s:run('ExportGroup U_LINK_RX.link rx', [1], [])
call TMatch(s:preview, '2/2 selected, 0 conflicts', 'default_nettype none')
call TMatch(join(getline(1, '$'), "\n"), '\.link_err_cnt (rx_err_cnt)', 'default_nettype none: written')
call s:run('ConnectUndo', [1], [])
call TEqual(getline(1, '$'), s:none, 'default_nettype none: undone')
call deletebufline(bufnr('%'), 1)
call TEqual(getline(1, '$'), s:before, 'as at the start')

call TDone('test_group_export_unwired')
