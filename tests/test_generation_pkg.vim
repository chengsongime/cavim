" :Inst and :CvAutoWire on a child whose ports and parameter defaults use
" package types and names it imports in its header (OpenTitan's uart:
" `module uart import uart_reg_pkg::*;`, `output tlul_pkg::tl_d2h_t tl_o`).
" The parent sees neither the import nor the child's other parameters, and a
" struct output declared as `logic` would be one bit wide.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore

let s:dir = TCopyFixture('generation_pkg')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(100)
  let s:r = cavim#lsp#execute('lazyverilog.connectInfo', [cavim#lsp#buffer_uri(), 'lazy'])
  if s:r.ok && type(s:r.result) == v:t_dict && has_key(get(s:r.result, 'modules', {}), 'UART')
    break
  endif
  sleep 100m
endfor

" ---- :Inst writes parameter defaults the parent can compile ------------------
call cursor(search('^$', 'n'), 1)
Inst UART U_UART
let s:text = join(getline(1, '$'), "\n")
call TMatch(s:text, '\.AlertAsyncOn\s*({uart_reg_pkg::NumAlerts\s*{1''b1}}\s*)',
      \ 'imported name qualified by the package the child imports')
call TFalse(s:text =~# 'gpio_reg_pkg', 'not the other package that declares NumAlerts')
call TTrue(s:text !~# 'RaclErrorRsp', 'a default that names another parameter is not frozen')
call TMatch(execute('messages'), 'default kept for RaclErrorRsp (computed from other parameters)', 'and that is said')
call TFalse(s:text =~# '(EnableRacl\s*)', 'no child parameter name left in the parent')
call TMatch(s:text, '\.Depth\s*(uart_reg_pkg::NumRegs \* 2\s*)', 'expression default qualified')

" ---- :CvAutoWire keeps package and struct types -------------------------------
call cursor(search('U_UART', 'n'), 1)
" The server parses the :Inst edit asynchronously; on a slow machine an
" immediate AutoWire still sees the old text and has nothing to add.
let s:uri = cavim#lsp#buffer_uri()
for s:i in range(100)
  let s:p = cavim#lsp#execute('lazyverilog.autowirepreview', [s:uri, line('.') - 1])
  if s:p.ok && !empty(s:p.result)
    break
  endif
  sleep 100m
endfor
let g:cavim.test_confirms = [1]
CvAutoWire
let s:text = join(getline(1, '$'), "\n")
call TMatch(s:text, 'bus_pkg::rsp_t\s\+tl_o;', 'struct output keeps its type')
call TMatch(s:text, 'bus_pkg::tx_t \[uart_reg_pkg::NumAlerts-1:0\]\s\+alert_tx_o;',
      \ 'packed array of a struct, dimension qualified')
call TMatch(s:text, 'logic \[(uart_reg_pkg::NumRegs \* 2)-1:0\]\s\+fill_o;\|logic \[5:0\]\s\+fill_o;',
      \ 'dimension from a parameter default that names an import')
call TMatch(s:text, '\nint\s\+count_o;', 'int stays int')
call TFalse(s:text =~# '\nlogic\s\+\(tl_o\|alert_tx_o\|count_o\);', 'no named type declared as logic')
let s:names = map(filter(getline(1, '$'), 'v:val =~# ''\(tl_o\|alert_tx_o\|fill_o\|count_o\);$'''),
      \ 'stridx(v:val, matchstr(v:val, ''\w\+;$''))')
call TEqual(len(uniq(sort(copy(s:names)))), 1, 'names aligned')
silent write

" ---- the generated parent compiles and has the child's widths -----------------
let s:src = ' bus_pkg.sv uart_reg_pkg.sv gpio_reg_pkg.sv uart.sv top.sv tb.sv'
if executable('iverilog') && executable('vvp')
  let s:cmd = 'iverilog -g2012 -s tb -o sim.out' . s:src . ' && vvp -n sim.out'
elseif executable('vcs')
  let s:cmd = 'vcs -full64 -sverilog -top tb -o simv' . s:src . ' > vcs.log 2>&1 && ./simv'
endif
if exists('s:cmd')
  let s:out = system('cd ' . shellescape(s:dir) . ' && ' . s:cmd)
  call TEqual(v:shell_error, 0, 'generated parent compiles: ' . s:out)
  call TMatch(s:out, 'BITS tl=66 alert=2 fill=6 count=32', 'declared widths match the ports')
else
  call TNote('simulation SKIPPED (no iverilog or vcs)')
endif

call TDone('test_generation_pkg')
