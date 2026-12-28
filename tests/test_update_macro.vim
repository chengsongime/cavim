" One port of an instance connected by a macro (`UNUSED_PIN) does
" not keep CvUpdate from the instance: new ports go next to a connection that
" is written out.  What it cannot do is named with file, line and reason.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:d = TCopyFixture('update_macro')
let s:top = s:d . '/top.sv'
execute 'edit' fnameescape(s:d . '/unit.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1]})
messages clear
CvUpdate UNIT
call TEqual([g:cavim.test_selects, g:cavim.test_confirms], [[], []], 'all answers used')
let s:msgs = execute('messages')
call TMatch(s:msgs, 'top\.sv:15  U_ALL: every connection comes from a macro', 'macros only: reason')
call TMatch(s:msgs, 'top\.sv:19  U_POS: connected by position', 'positional: reason')
call TTrue(s:msgs !~# 'U_\%(LAST\|LINE\|FIRST\):', 'the others are not reported')
call TEqual(readfile(s:top)[5:], [
      \ '    UNIT U_LAST (',
      \ '        .clk_i (clk),      // written out',
      \ '        .flush_i (),',
      \ '        .busy_o (),',
      \ '        `UNUSED_PIN (q_o)',
      \ '    );',
      \ '    UNIT U_LINE (.clk_i(clk), .flush_i(), .busy_o(), `UNUSED_PIN(q_o));',
      \ '    UNIT U_FIRST (',
      \ '        `CLOCK(clk),',
      \ '        .q_o (q),',
      \ '        .flush_i (),',
      \ '        .busy_o ()',
      \ '    );',
      \ '    UNIT U_ALL (',
      \ '        `CLOCK(clk),',
      \ '        `UNUSED_PIN(q_o)',
      \ '    );',
      \ '    UNIT U_POS (clk, 1''b0);',
      \ 'endmodule'], 'new ports next to a written connection')

" A binding of a removed port that a macro writes is never touched.
let s:now = readfile(s:top)
call setline(1, map(getline(1, '$'), 'substitute(v:val, "q_o", "data_o", "g")'))
call cavim#config_set({'test_selects': [4, 0], 'test_confirms': [1, 1]})
messages clear
CvUpdate UNIT
call TMatch(execute('messages'), 'CvUpdate: unsafe stale binding at TOP\.U_LAST', 'stale macro binding refused')
call TEqual(readfile(s:top), s:now, 'nothing changed')
call TDone('test_update_macro')
