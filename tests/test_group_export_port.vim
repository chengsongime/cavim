" :cvconnectexport of one port of an instance.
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

" One port, under a name and under its own.
let s:preview = s:run('ExportGroup U_LINK_RX.link_err_cnt rx_errors', [1], [])
call TMatch(s:preview, '1/1 selected, 0 conflicts', 'one port')
call TEqual(getline(1, 4), ['module C2C_TOP (', '    input  logic clk,', '    output logic [7:0] rx_errors', ');'], 'one port: declared')
call TEqual(getline(11), '        .link_err_cnt (rx_errors)', 'one port: connected')
call s:undo('one port')
call s:run('ExportGroup U_LINK_RX.link_err_cnt', [1], [])
call TEqual(getline(3), '    output logic [7:0] link_err_cnt', 'its own name')
call TEqual(getline(11), '        .link_err_cnt (link_err_cnt)', 'its own name: connected')
call s:compiles('one port')
call s:undo('its own name')
call s:run('ExportGroup U_LINK_RX.irq', [1], [])
call TEqual(getline(3), '    output logic irq', 'a port without a connection')
call s:undo('irq')

" The new name was typed at the port first (nothing declares it): only the
" declaration is written.  Named elsewhere too, it may be driven there.
let s:fresh = s:before
call setline(10, '        .link_err_cnt (rx_errors)')
let s:before = getline(1, '$')
call cavim#lsp#wait_parsed(bufnr('%'), 10000)
let s:preview = s:run('ExportGroup U_LINK_RX.link_err_cnt rx_errors', [1], [])
call TMatch(s:preview, '1/1 selected, 0 conflicts', 'typed before: no conflict')
call TEqual(getline(3), '    output logic [7:0] rx_errors', 'typed before: declared')
call TEqual(getline(5, '$'), s:before[3:], 'typed before: nothing else changes')
call s:compiles('typed before')
call s:undo('typed before')
call append(11, '    assign rx_errors = 8''d0;')
call cavim#lsp#wait_parsed(bufnr('%'), 10000)
call TMatch(s:run('ExportGroup U_LINK_RX.link_err_cnt rx_errors', [0], []), 'name in use / possible driver', 'driven elsewhere')
silent %delete _
call setline(1, s:fresh)
let s:before = s:fresh
call cavim#lsp#wait_parsed(bufnr('%'), 10000)

" A group needs its name, and what is not there is told in one line.
call s:run('ExportGroup U_LINK_RX.link', [1], [])
call TMatch(execute('messages'), 'ConnectExport: link is a group, name its new ports: :CvConnectExport U_LINK_RX.link NAME', 'a group')
call s:run('ExportGroup U_LINK_RX.nosuch', [1], [])
call TMatch(execute('messages'), '\n[^\n]*ConnectExport: no port nosuch, SYS_TOP.U_C2C.U_LINK_RX has no ports nosuch_\*; its groups: dbg, link, req, state$', 'neither')
call TTrue(max(map(split(execute('messages'), "\n"), 'strdisplaywidth(v:val)')) < 120, 'in one line')
call TEqual(getline(1, '$'), s:before, 'nothing written')

" <Tab>: the groups, then the ports in none; ports of a group when no group fits.
call TEqual(cavim#group#complete('U_LINK_RX.', 'CvConnectExport U_LINK_RX.', 26),
      \ map(['dbg', 'link', 'req', 'state', 'clk', 'irq'], '"U_LINK_RX." . v:val'), 'groups and single ports')
call TEqual(cavim#group#complete('U_LINK_RX.link_', 'CvConnectExport U_LINK_RX.link_', 31),
      \ ['U_LINK_RX.link_err_cnt', 'U_LINK_RX.link_up'], 'the ports of a group')
call TEqual(cavim#group#complete('U_LINK_RX.', 'CvConnectGroup U_LINK_RX.', 25),
      \ map(['dbg', 'link', 'req', 'state'], '"U_LINK_RX." . v:val'), 'ConnectGroup takes groups')
call TDone('test_group_export_port')
