" The testbench template with the ports of its DUT (:cvnew tb and a new
" tb_x.sv): parameters, signals, a clock and reset for each domain, start
" values; the plain template when the project has no such module.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden
let s:dir = TCopyFixture('cvnew_tb')
execute 'cd' fnameescape(s:dir)

function! s:leave() abort
  call feedkeys("\<Esc>", 'xt')
  call vsnip#deactivate()
endfunction
function! s:block(from, to) abort
  let l:a = match(getline(1, '$'), a:from)
  return l:a < 0 ? [] : getline(l:a + 1, match(getline(1, '$'), a:to, l:a) + 1)
endfunction

edit rtl/cross.sv
call TTrue(TWaitForServer(), 'server runs')
for s:i in range(100)
  if len(cavim#inst#modules()) >= 4 | break | endif
  sleep 100m
endfor

" ---- from the module's own file: named after it, beside the testbenches ----
call search('DATA_WIDTH')
call TEqual(cavim#extras#new_command('tb'), 1, ':cvnew tb in a module')
call TEqual(fnamemodify(expand('%'), ':p:.'), 'tb/tb_cross.sv', 'its file')
call s:leave()
call TEqual(s:block('^parameter CLK_PERIOD', '^$'), ['parameter CLK_PERIOD = 10; // ns', 'parameter DST_CLK_PERIOD = 7.4; // ns', 'parameter DLY = 0.1;',
      \ 'parameter DATA_WIDTH = 8;', 'parameter DEPTH      = DATA_WIDTH * 2;', 'parameter NAME       = "a$b";', ''], 'parameters')
call TEqual(s:block('^logic', '^$'), ['logic  src_clk   ;', 'logic  src_rst_n ;', 'logic  dst_clk   ;', 'logic  dst_rst   ;', ''], 'clocks and resets')
call TEqual(s:block('^// DUT signals', '^$')[2:], [
      \ 'logic                             src_clk_en       ;',
      \ 'logic            [DATA_WIDTH-1:0] src_data         ;',
      \ 'BUS_PKG::state_t                  src_state        ;',
      \ 'BUS_PKG::beat_t                   src_beat         ;',
      \ 'logic signed     [3:0]            src_bias         ;',
      \ 'logic            [3:0]            src_id           ;',
      \ 'logic            [7:0]            src_table  [0:3] ;',
      \ 'logic            [3:0]            dst_cnt          ;',
      \ 'BUS_PKG::beat_t                   dst_beat         ;',
      \ 'wire                              pad              ;', ''], 'signals')
call TEqual(s:block('^CROSS #(', '^);'), ['CROSS #(', '    .DATA_WIDTH (DATA_WIDTH),', '    .DEPTH      (DEPTH     ),',
      \ '    .NAME       (NAME      )', ') U_DUT (', '    .src_clk    (src_clk   ),', '    .src_rst_n  (src_rst_n ),',
      \ '    .src_clk_en (src_clk_en),', '    .src_data   (src_data  ),', '    .src_state  (src_state ),',
      \ '    .src_beat   (src_beat  ),', '    .src_bias   (src_bias  ),', '    .src_id     (src_id    ),',
      \ '    .src_table  (src_table ),', '    .dst_clk    (dst_clk   ),', '    .dst_rst    (dst_rst   ),',
      \ '    .dst_cnt    (dst_cnt   ),', '    .dst_beat   (dst_beat  ),', '    .pad        (pad       )', ');'], 'instance')
let s:text = join(getline(1, '$'), "\n")
call TMatch(s:text, '#(DST_CLK_PERIOD / 2\.0) dst_clk = \~dst_clk;', 'the second clock has its own period')
call TMatch(s:text, "dst_rst = 1'b1;\n    repeat (5) begin\n        @(posedge dst_clk);\n    end\n    @(negedge dst_clk) dst_rst = 1'b0;", 'its reset is active high')
call TMatch(s:text, "@(negedge src_clk) src_rst_n = 1'b1;", 'the first reset')
call TMatch(s:text, "initial begin\n    src_clk_en = '0;\n    src_data = '0;\n    src_state = BUS_PKG::state_t'(0);\n    src_beat = BUS_PKG::beat_t'(0);\n    src_bias = '0;\n    src_id = '0;\n    src_table = '{default: '0};\n    @(posedge src_rst_n);", 'start values')
call TFalse(s:text =~# '\C\<clk\>\|\<rst_n\>\|TODO: one line', 'nothing of the plain template left')
silent write
CvProjectAdd
silent CvLint
call TEqual(map(getqflist(), 'v:val.text'), [], 'lint has nothing to say')

" ---- the module at the cursor of two; an active-high reset; an interface ----
edit rtl/plain.sv
call search('^module Plain')
call TEqual(cavim#extras#new_command('tb'), 1, 'the second module of a file')
call s:leave()
call TEqual(expand('%:t'), 'tb_plain.sv', 'its file')
call TEqual(s:block('^Plain U_DUT', '^);'), ['Plain U_DUT (', '    .clk (clk   ),', '    .rst (~rst_n),', '    .a   (a     ),',
      \ '    .y   (y     ),', '    .m   (m     )', ');'], 'instance')
call TTrue(index(getline(1, '$'), '// TODO: port m is an interface, BUS_IF.mst') > 0, 'the interface is named')
silent write

" ---- a new file by name, Verilog ----
edit tb/tb_old.v
call s:leave()
call TEqual(s:block('^OLD #(', '^);'), ['OLD #(', '    .W (W)', ') U_DUT (', '    .clk_i  (clk_i ),', '    .rst_ni (rst_ni),',
      \ '    .a      (a     ),', '    .y      (y     )', ');'], 'instance in Verilog')
call TEqual(s:block('^// DUT signals', '^$')[2:], ['reg  [W-1:0] a ;', 'wire [W-1:0] y ;', ''], 'signals in Verilog')
call TEqual(s:block('^reg ', '^$'), ['reg  clk_i  ;', 'reg  rst_ni ;', ''], 'clock and reset in Verilog')
silent write

" ---- no such module: as before ----
edit tb/tb_nosuch.sv
call s:leave()
call TEqual(s:block('^NOSUCH U_DUT', '^);'), ['NOSUCH U_DUT (', '    .clk   (clk  ),', '    .rst_n (rst_n)', ');'], 'the plain template')
call TTrue(search('TODO: one line per DUT port', 'nw') > 0, 'with its note')
silent write

" ---- the testbench is there: opened, not filled again ----
edit rtl/cross.sv
call search('DATA_WIDTH')
call TEqual(cavim#extras#new_command('tb'), 0, 'made before')
call TEqual(expand('%:t'), 'tb_cross.sv', 'opened')

if executable('iverilog')
  let s:out = system('iverilog -g2005 -tnull rtl/old.v tb/tb_old.v')
  call TEqual(v:shell_error, 0, 'Verilog compiles: ' . s:out)
endif
call TDone()
