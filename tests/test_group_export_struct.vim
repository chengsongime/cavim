" :cvconnectexport of ports whose type a package declares.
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

" A struct port, and the placeholders .req_flitv (req_flitv), .req_ready
" (req_ready) beside it.
let s:preview = s:run('ExportGroup U_LINK_RX.req rx_req', [1], [])
call TMatch(s:preview, '3/3 selected, 0 conflicts', 'nothing is in the way')
call TMatch(s:preview, '\[x\] SYS_TOP.U_C2C.U_LINK_RX.req_flit -> rx_req_flit (C2C_PKG::req_flit_t)\n', 'the struct')
call TEqual(getline(1, '$'), [
      \ 'module C2C_TOP (',
      \ '    input  logic clk,',
      \ '    output C2C_PKG::req_flit_t rx_req_flit,',
      \ '    output logic rx_req_flitv,',
      \ '    input  logic rx_req_ready',
      \ ');',
      \ '    LINK_RX U_LINK_RX (',
      \ '        .clk          (clk),',
      \ '        .req_flitv    (rx_req_flitv),',
      \ '        .req_flit     (rx_req_flit),',
      \ '        .req_ready    (rx_req_ready),'] + s:before[8:], 'the module after it')
call s:compiles('group')
call s:undo('group')

" The name AutoInst gave is the name of the new port.
let s:preview = s:run('ExportGroup U_LINK_RX.req req', [1], [])
call TMatch(s:preview, '3/3 selected, 0 conflicts', 'its own name is free')
call TMatch(join(getline(1, '$'), "\n"), 'output logic req_flitv,.*\.req_flitv    (req_flitv),\n *\.req_flit     (req_flit),', 'same names')
call s:compiles('same names')
call s:undo('same names')

" enum and typedef; the type of the child alone.
let s:preview = s:run('ExportGroup U_LINK_RX.state st', [1], [])
call TMatch(join(getline(1, 6), "\n"), 'input  C2C_PKG::credit_t st_credit,\n *output C2C_PKG::link_state_t st_cur\n', 'enum and vector typedef')
call s:compiles('enum')
call s:undo('enum')
let s:preview = s:run('ExportGroup U_LINK_RX.dbg dbg', [2, 1], [1, 0])
call TMatch(s:preview, 'dbg_valid', 'the other field')
call TMatch(join(getline(1, 5), "\n"), 'output logic dbg_valid\n', 'the safe field alone')
call s:undo('own type')
let s:preview = s:run('ExportGroup U_LINK_RX.dbg_own dbg_own', [1], [])
call TMatch(s:preview, 'type own_t in LINK_RX is not visible outside its module, move it to a package', 'why not')
call TEqual(getline(1, '$'), s:before, 'own type: nothing written')

" Through two modules.
execute 'edit' fnameescape(s:dir . '/sys_top.sv')
let s:preview = s:run('ExportGroup U_C2C.U_LINK_RX.req c2c', [1], [])
call TMatch(s:preview, '3/3 selected, 0 conflicts', 'two levels')
call TMatch(join(getline(1, '$'), "\n"), 'output C2C_PKG::req_flit_t c2c_flit,.*\.c2c_flit (c2c_flit)', 'the outer module')
call TMatch(join(getbufline(bufnr(s:dir . '/c2c_top.sv'), 1, '$'), "\n"),
      \ 'output C2C_PKG::req_flit_t c2c_flit,.*\.req_flitv    (c2c_flitv),\n *\.req_flit     (c2c_flit)', 'the inner module')
silent wall
call s:compiles('two levels')
call TDone('test_group_export_struct')
