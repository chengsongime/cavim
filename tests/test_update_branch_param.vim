" :CvUpdate with Wires: the wire stands above the `ifdef that the instance begins in,
" so its width is a number when its localparam is declared inside the branch.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('update_branch_param')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
messages clear
call cavim#config_set({'test_confirms': [3, 1], 'test_selects': [1, 0]})
CvUpdate cnt
call TMatch(execute('messages'), 'CvUpdate cnt: 3 instance(s) updated\.', 'all are updated')
call TMatch(join(g:cavim_last_confirm_preview, "\n"), '! fixed width (its parameters are not visible at the declaration): u_x_cnt_o', 'preview: why a number')
let s:text = join(getline(1, '$'), "\n")
call TMatch(s:text, "\n  wire \\[11:0\\] u_x_cnt_o;\n  `ifdef NETLIST\n  netlist u_x (", 'declared in the branch: a number, above the `ifdef')
call TMatch(s:text, "localparam CW = 12;\n  wire \\[CW-1:0\\] u_y_cnt_o;\n  `ifdef NETLIST\n  netlist u_y (", 'declared above the `ifdef: its name')
call TMatch(s:text, "localparam CW = 12;\n  wire \\[CW-1:0\\] u_z_cnt_o;\n  cnt #", 'no `ifdef: its name')
for s:name in ['x', 'y', 'z']
  call TMatch(s:text, '\.cnt_o *(u_' . s:name . '_cnt_o)', 'connected: u_' . s:name)
endfor
if executable('iverilog')
  silent write
  for s:define in ['', '-DNETLIST ']
    call TEqual(systemlist('iverilog -g2012 -Wimplicit -t null ' . s:define . shellescape(s:dir . '/top.sv')), [], s:define . 'compiles')
  endfor
endif
call TDone('test_update_branch_param')
