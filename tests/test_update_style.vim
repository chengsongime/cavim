" :CvUpdate writes what a person would: a new wire above
" the comment of its instance, a new connection behind the last one, names
" without i_ and _o, an empty connection of a removed port goes, and one
" question for a generate loop.  :CvImpact names an instance outside the top.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:d = TCopyFixture('update_style')
let g:cavim = {}
execute 'edit' fnameescape(s:d . '/domain.sv')
let s:domain = bufnr('%')
let s:before = getline(1, '$')
execute 'edit' fnameescape(s:d . '/timer.sv')
call TTrue(TWaitForServer(), 'server ready')

" timer loses overflow_o and has a new output
silent %s/overflow_o\ze$/busy_o/
silent %s/assign overflow_o/assign busy_o/
call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [3, 1]})
messages clear
CvUpdate timer
let s:last = split(execute('messages'), "\n")[-1]
call TEqual(s:last, '[Cavim] CvUpdate timer: 6 instance(s) updated. timer.sv is not saved yet', 'one short line')
let s:text = join(getbufline(s:domain, 1, '$'), "\n")
function! s:has(lines, label) abort
  call TTrue(stridx(s:text, join(a:lines, "\n")) >= 0, a:label)
endfunction
call s:has(['  assign exp_o = exp;', '', '  wire timer_busy;', '  // the first timer', '  // counts the clock', '  timer i_timer (',
      \ '    .clk_i      ( clk_i  ),', '    .en_i       ( 1''b1   ),', '    .expired_o  ( exp[0] ),',
      \ '    .busy_o     ( timer_busy )', '  );'], 'wire above the comment, the empty connection is gone with its line')
call s:has(['', '  wire timer_b_busy;', '  /* another one,', '     with a condition */', '  timer i_timer_b (', '    .clk_i      ( clk_i  ),',
      \ '`ifdef GATED'], 'above a block comment, nothing in front of the list')
call s:has(['`endif', '    .expired_o  ( exp[1] ),', '    .busy_o     ( timer_b_busy )', '  );'], 'behind the last connection, which stands in every configuration')
call s:has(['  assign ovf = 1''b0; // not about the timer below', '  wire u_one_busy_o;', '  timer u_one ('], 'a comment behind code is not one of the instance')
call s:has(['  timer u_one ( .clk_i( clk_i ), .en_i( 1''b1 ), .expired_o( exp[2] ), .busy_o( u_one_busy_o ) );'], 'on one line')
call s:has(['    .en_i       ( 1''b1   ),', '    .expired_o  ( exp[3] ),', '    .busy_o     ( u_last_busy_o )', '  );'], 'in the place of the last one')
call s:has(['    /* CV stale: .overflow_o (        ) */ // left open: never overflows', '    .expired_o  (        ),', '    .busy_o     ( u_note_busy_o )', '  );'], 'one with a note stays as a comment')
call s:has(['/* CV stale: .overflow_o ( ovf    ) */', '    .expired_o  (        ),', '    .busy_o     ( u_net_busy_o )', '  );'], 'one with a net stays as a comment')
call TEqual(count(s:text, 'overflow_o'), 2, 'nothing else is left of it')
call cavim#config_set({'test_confirms': [1]})
CvUndo
call TEqual(getbufline(s:domain, 1, '$'), s:before, 'undone')

"" ── connections of removed ports, however the list is written ─────────────
execute 'edit' fnameescape(s:d . '/gone.sv')
let s:gone = getline(1, '$')
silent! g/^  input  logic [bd]_i/d
silent %s/^  input  logic c_i,/  input  logic c_i/
let s:changed = getline(1, '$')
call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1]})
CvUpdate part
call TEqual(getline(search('^module lists'), '$'), [
      \ 'module lists (input logic x);',
      \ '  part i_1 (.a_i(), .c_i(x) /* CV stale: .d_i(x) */);',
      \ '  part i_2 (.a_i(x), .c_i(x));',
      \ '  part i_3 (',
      \ '      .a_i(),',
      \ '      .c_i()',
      \ '  );',
      \ '  part i_4 (',
      \ '    .a_i ( x ),',
      \ '    .c_i ( x ) // c',
      \ '  );',
      \ '  part i_5 (',
      \ '    .a_i ( x )',
      \ '    , .c_i ( x )',
      \ '  );',
      \ '  part i_6 (',
      \ '    .a_i (),',
      \ '    .c_i ()',
      \ '    );',
      \ '  part i_7 (',
      \ '    .a_i (),',
      \ '    .c_i ( x )',
      \ '  );',
      \ 'endmodule'], 'the lists')
call cavim#config_set({'test_confirms': [1]})
CvUndo
call TEqual(getline(1, '$'), s:changed, 'undone')

" ── a generate loop is one place: one question ───────────────────────────
execute 'edit' fnameescape(s:d . '/cell_b.sv')
silent %s/q_o$/q_o,\r  output logic r_o/
call cavim#config_set({'test_selects': [], 'test_confirms': [1]})
messages clear
CvUpdate cell_b
call TMatch(execute('messages'), 'CvUpdate cell_b: 4 instance(s) updated', 'one path chosen, one question')
call TEqual(g:cavim.test_confirms, [], 'the question was asked')
call TMatch(join(getbufline(s:domain, 1, '$'), "\n"), '\n      \.q_o   (       ),\n      \.r_o   ()\n    );', 'updated')

" ── a parent that is used twice still asks ───────────────────────────────
execute 'edit' fnameescape(s:d . '/two.sv')
silent 2s/$/,\r  input  logic en_i/
let s:two = getline(1, '$')
call cavim#config_set({'test_selects': [], 'test_confirms': [1, 0]})
CvUpdate leaf_c
call TMatch(g:cavim_last_confirm, 'Shared source also changes:\n  tb\.i_wrap_b\.\S*i_leaf\n', 'the other parent is named')
call TEqual(getline(1, '$'), s:two, 'refused')
call cavim#config_set({'test_confirms': [1, 1]})
CvUpdate leaf_c
call TMatch(join(getline(1, '$'), "\n"), '\n    leaf_c i_leaf ( \.clk_i( clk_i ), \.en_i() );', 'accepted, on one line')

" ── :CvImpact and an instance outside [design].top ───────────────────────
execute 'buffer' s:domain
messages clear
CvImpact domain
call TMatch(execute('messages'), 'CvImpact domain \[\w\+\] \d/1 instances affected; 1 more not below \[design\]\.top: \f*old_top\.sv:3', 'the other top is named')
call TEqual(getloclist(0, {'context': 1}).context.total, 1, 'not counted')
messages clear
CvImpact cell_b
call TFalse(execute('messages') =~# 'not below', 'all below the top')

" ── the project says how a net is named ──────────────────────────────────
call writefile(['[autoinst]', 'output = "{inst_short}_{port}_w"'], s:d . '/lazyverilog.toml', 'a')
execute 'buffer' bufnr('timer.sv')
call append(search('expired_o'), '  output logic late_o,')
call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [3, 1]})
CvUpdate timer
call TMatch(join(getbufline(s:domain, 1, '$'), "\n"), '\.late_o *( one_late_o_w )', 'the output name of [autoinst]')
call TDone('test_update_style')
