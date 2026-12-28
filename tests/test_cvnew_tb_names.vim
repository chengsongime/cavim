" The testbench of :cvnew: clocks and resets are the ports with such a name, an
" active-high reset is released, enum parameters of any base type stay with the DUT.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden

" ---- names ----
function! s:ports(names) abort
  return map(copy(a:names), '{"name": v:val, "direction": "input", "bits": 1}')
endfunction
let s:clocks = ['clk', 'clk_i', 'clock', 'sys_clk_i', 'sysclk', 'aclk', 'clkin', 'clk_in', 'clka', 'clk50m', 'clk_div2', 'CLK_P', 'ck']
let s:resets = ['rst', 'rst_n', 'rst_ni', 'rstn', 'rstni', 'reset', 'reset_in', 'rst_in', 'aresetn', 'HRESETn', 'sysrst_n', 'nrst', 'rst_main', 'clk_rst_n', 'por_rst_an', 'rst0_n', 'rst_n_sync', 'trst_b', 'perstn0']
let s:data = ['first', 'burst_i', 'worst', 'last', 'r_rsp_first_i', 'alu_instr_first_cycle_i', 'clk_en_i', 'clken', 'pulp_clock_en_i', 'clk_sel_i', 'clock_gate_i',
      \ 'clk_req', 'rst_en_i', 'reset_req_i', 'rst_n_sync_en', 'rstrb', 'tick_i', 'lock']
let s:c = cavim#tb#clocks(s:ports(s:clocks + s:resets + s:data))
call TEqual(s:c.clocks, s:clocks, 'the clocks')
call TEqual(s:c.resets, s:resets, 'the resets')
call TEqual(cavim#tb#clocks(s:ports(['tck_i', 'spi_sck', 'stick', 'clk_sel_i']), 1), {'clocks': ['tck_i', 'spi_sck'], 'resets': []}, 'for a .sgdc')
call TEqual(filter(copy(s:resets), '!cavim#tb#active_low(v:val)'), ['rst', 'reset', 'reset_in', 'rst_in', 'rst_main'], 'active high')

let s:dir = TCopyFixture('cvnew_tb_names')
execute 'cd' fnameescape(s:dir)
function! s:block(from, to) abort
  let l:a = match(getline(1, '$'), a:from)
  return l:a < 0 ? [] : getline(l:a + 1, match(getline(1, '$'), a:to, l:a) + 1)
endfunction
function! s:tb(name) abort
  execute 'edit' a:name
  call feedkeys("\<Esc>", 'xt')
  call vsnip#deactivate()
endfunction
" What the compiler says about the testbench.
function! s:lint() abort
  silent write
  CvProjectAdd
  silent CvLint
  return map(getqflist(), 'v:val.lnum . ": " . v:val.text')
endfunction

edit ports.sv
call TTrue(TWaitForServer(), 'server runs')
for s:i in range(100)
  if len(cavim#inst#modules()) >= 6 | break | endif
  sleep 100m
endfor

" ---- first and last are data ----
call s:tb('tb_stream.sv')
call TEqual(s:block('^STREAM U_DUT', '^)'), ['STREAM U_DUT (', '    .clk          (clk         ),', '    .first        (first       ),',
      \ '    .last_burst_i (last_burst_i),', '    .rst_n        (rst_n       ),', '    .q            (q           )', ');'], 'STREAM: the instance')
call TEqual(s:block('^logic', '^$'), ['logic  clk   ;', 'logic  rst_n ;', ''], 'STREAM: one clock, one reset')
call TMatch(join(getline(1, '$'), "\n"), "initial begin\n    first = '0;\n    last_burst_i = '0;\n", 'STREAM: start values')
call TEqual(s:lint(), [], 'STREAM: it compiles')

" ---- enable and select have a start value ----
call s:tb('tb_gate.sv')
call TEqual(s:block('^logic', '^$'), ['logic  clk_i  ;', 'logic  rst_ni ;', ''], 'GATE: one clock, one reset')
call TMatch(join(getline(1, '$'), "\n"), "initial begin\n    clk_en_i = '0;\n    clk_sel_i = '0;\n    rst_en_i = '0;\n", 'GATE: start values')
call TEqual(s:lint(), [], 'GATE: it compiles')

" ---- an active-high reset is released, also beside another one ----
call s:tb('tb_both.sv')
call TEqual(s:block('^logic', '^$'), ['logic  clk   ;', 'logic  rst_n ;', 'logic  rst   ;', ''], 'BOTH: each reset once')
call TMatch(join(getline(1, '$'), "\n"), "rst = 1'b1;\n\\_.*@(negedge clk) rst = 1'b0;", 'BOTH: rst is active high')
call TEqual(s:lint(), [], 'BOTH: it compiles')
call s:tb('tb_board.sv')
call TEqual(s:block('^BOARD U_DUT', '^)')[1:2], ['    .clk_in   (clk_in),', '    .reset_in (~rst_n),'], 'BOARD: reset_in is active high')
call TEqual(s:lint(), [], 'BOARD: it compiles')
if executable('iverilog') && executable('vvp')
  let s:text = filter(getline(1, '$'), 'v:val !~# "\\$fsdb"')
  let s:top = matchstr(join(s:text, "\n"), '\C\%(^\|\n\)module \zs\w\+')
  call writefile(s:text + ['module stop;', 'initial #1000 begin', '    $display("counted %0d", ' . s:top . '.cnt > 0);', '    $finish;', 'end', 'endmodule'], 'sim.sv')
  let s:out = system('iverilog -g2012 -s ' . s:top . ' -s stop -o sim.vvp ports.sv sim.sv && vvp sim.vvp')
  call TMatch(s:out, 'counted 1', 'BOARD: the DUT runs')
else
  call TNote('simulation SKIPPED (no iverilog)')
endif

" ---- enums of any base type stay with the DUT, numbers do not ----
call s:tb('tb_labels.sv')
call TEqual(s:block('^parameter DLY', '^$'), ['parameter DLY = 0.1;', "parameter START = 32'h2000;", 'parameter WIDTH = mode_pkg::WIDTH;',
      \ 'parameter DEPTH = WIDTH * 2;', 'parameter PLAIN = mode_pkg::WIDTH;', ''], 'LABELS: parameters')
call TEqual(s:lint(), [], 'LABELS: it compiles')
call s:tb('tb_imported.sv')
call TEqual(s:block('^parameter DLY', '^$'), ['parameter DLY = 0.1;', 'parameter W = 4;', ''], 'IMPORTED: parameters')
call TEqual(s:lint(), [], 'IMPORTED: it compiles')
call TDone('test_cvnew_tb_names')
