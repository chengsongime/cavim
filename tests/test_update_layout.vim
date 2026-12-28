" CvUpdate adds the missing bindings after the last one, the comma
" before its comment, in the bindings' indent and '(' column (a name too
" long for it gets one space; existing lines are not realigned); a
" one-line instance stays on one line.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_layout')
let s:top = s:d . '/top.sv'
execute 'edit' fnameescape(s:d . '/unit.sv')
call TTrue(TWaitForServer(), 'server ready')
sleep 750m
" Select all, preview; apply.
call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1]})
CvUpdate UNIT
call TEqual([g:cavim.test_selects, g:cavim.test_confirms], [[], []], 'all answers used')
call TEqual(readfile(s:top), [
      \ 'module TOP;',
      \ '    logic       clk;',
      \ '    logic [7:0] q;',
      \ '    UNIT U_A (',
      \ '        .clk_i (clk),',
      \ '        .q_o   (q),      // data out',
      \ '        .flush_i (),',
      \ '        .busy_o ()',
      \ '    );',
      \ '    UNIT U_B (.clk_i(clk), .q_o(), .flush_i(), .busy_o());',
      \ 'endmodule'], 'layout kept')
call TDone('test_update_layout')
