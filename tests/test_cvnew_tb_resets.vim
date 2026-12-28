" The testbench of :cvnew: more names of clocks and resets, their active level, a DUT
" that drives the name of a testbench signal, and each reset on the clock of its domain.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden

" ---- names ----
function! s:ports(names) abort
  return map(copy(a:names), '{"name": v:val, "direction": "input", "bits": 1}')
endfunction
let s:clocks = ['clkwr', 'clkrd', 'clkref', 'clkin1', 'clkdiv2', 'clkx2', 'clockwr', 'clkext', 'clksys', 'clkcore', 'clkmem', 'clkbus', 'clkdiv', 'clkAdc', 'CLKARDCLK', 'bsg_clk_gen_i']
let s:high = ['rstwr', 'rstrd', 'resetSync', 'rstSync', 'resetall', 'RSTRAMB', 'rst_in', 'rstin', 'reset_in', 'resetin', 'rst_main', 'arst_i', 'clk_rst']
let s:low = ['rstb', 'resetb', 'rstb_i', 'arstb', 'rstl', 'resetl', 'rst_bar', 'rst_x', 'rstz', 'rst_n0', 'rst_n1', 'rst_ni_0', 'rst_sys_n_sync', 'nareset', 'n_rst',
      \ 'rst_l_sync', 'rstwrn', 'rst_in_n', 'clkgen_rst_b']
let s:data = ['clkenb', 'clkenable', 'clk_en0', 'sysclken', 'clkwren', 'clksel', 'clkgate', 'clkpol', 'clk_pol', 'clkgen', 'clkcnt', 'clkreq', 'clkack', 'clkvalid', 'clkctl_sleep',
      \ 'rsten', 'rstb_en', 'rstcnt', 'rst_cnt', 'reset_done', 'resetval', 'rstart', 'bus_rstart_i', 'rstate', 'rstall', 'wrstrb', 'rstrobe', 'burstlen', 'firstn', 'worst']
let s:c = cavim#tb#clocks(s:ports(s:clocks + s:high + s:low + s:data))
call TEqual(s:c.clocks, s:clocks, 'the clocks')
call TEqual(s:c.resets, s:high + s:low, 'the resets')
call TEqual(filter(copy(s:c.resets), 'cavim#tb#active_low(v:val, s:c.resets)'), s:low, 'active low')
call TEqual(map(['rsta', 'rstb'], 'cavim#tb#active_low(v:val, ["rsta", "rstb"])'), [0, 0], 'the resets of ports A and B')

let s:dir = TCopyFixture('cvnew_tb_resets')
execute 'cd' fnameescape(s:dir)
function! s:tb(name) abort
  execute 'edit' a:name
  call feedkeys("\<Esc>", 'xt')
  call vsnip#deactivate()
  silent write
  CvProjectAdd
  silent CvLint
  call TEqual(map(getqflist(), 'v:val.lnum . ": " . v:val.text'), [], a:name . ' compiles')
  return join(getline(1, '$'), "\n")
endfunction
" [reset, its clock, the clock it is released on] of each reset in text.
function! s:resets(text) abort
  let l:out = []
  call substitute(a:text, '@(posedge \(\w\+\));\n    end\n    @(negedge \(\w\+\)) \(\w\+\) = 1''b\d;', '\=add(l:out, [submatch(3), submatch(1), submatch(2)])[-1][0]', 'g')
  return l:out
endfunction

edit ports.sv
call TTrue(TWaitForServer(), 'server runs')
for s:i in range(100)
  if len(cavim#inst#modules()) >= 7 | break | endif
  sleep 100m
endfor

" ---- each clock runs, each reset is released on its own ----
let s:text = s:tb('tb_dual.sv')
call TEqual(s:resets(s:text), [['rst_n', 'clkwr', 'clkwr'], ['rstrd', 'clkrd', 'clkrd']], 'DUAL: the resets')
call TMatch(s:text, '\.rstwr (\~rst_n)', 'DUAL: rstwr is active high')
call TFalse(s:text =~# "= '0;", 'DUAL: no start value for a clock or reset')
let s:text = s:tb('tb_doms.sv')
call TEqual(s:resets(s:text), [['rst_a_n', 'clk_a', 'clk_a'], ['rst_b_n', 'clk_b', 'clk_b'], ['rst_n', 'clk_a', 'clk_a']], 'DOMS: each on the clock of its domain')
let s:text = s:tb('tb_highs.sv')
call TEqual(s:resets(s:text), [['rst_n', 'clk_b', 'clk_b'], ['rst_a', 'clk_a', 'clk_a'], ['rst_c', 'clk_c', 'clk_c']], 'HIGHS: rst_n first, with its clock')
call TMatch(s:text, "rst_a = 1'b1;\\_.*rst_a = 1'b0;", 'HIGHS: rst_a is active high')

" ---- the DUT drives rst_n or clk ----
let s:text = s:tb('tb_rsync.sv')
call TEqual(filter(split(s:text, "\n"), 'v:val =~# "^logic"'), ['logic  clk      ;', 'logic  tb_rst_n ;', 'logic rst_n ;'], 'RSYNC: each signal once')
call TMatch(s:text, '\.rst   (\~tb_rst_n),\n    \.rst_n (rst_n    )', 'RSYNC: the instance')
let s:text = s:tb('tb_osc.sv')
call TEqual(s:resets(s:text), [['tb_rst_n', 'tb_clk', 'tb_clk']], 'OSC: no clock and no reset of its own')

" ---- enum parameters behind a comment with // in it ----
let s:text = s:tb('tb_notes.sv')
call TEqual(filter(split(s:text, "\n"), 'v:val =~# "^parameter"')[2:], ['parameter WIDTH = types_pkg::WIDTH;'], 'NOTES: the parameters')

" ---- rstb is active low: the DUT runs ----
let s:text = s:tb('tb_rstb.sv')
call TMatch(s:text, '\.rstb (rstb)', 'RSTB: the instance')
if executable('iverilog') && executable('vvp')
  let s:lines = filter(split(s:text, "\n"), 'v:val !~# "\\$fsdb"')
  let s:top = matchstr(s:text, '\C\%(^\|\n\)module \zs\w\+')
  call writefile(readfile('ports.sv')[: match(readfile('ports.sv'), '^// A reset sync') - 1], 'dut.sv')
  call writefile(s:lines + ['module stop;', 'initial #1000 begin', '    $display("counted %0d", ' . s:top . '.cnt > 0);', '    $finish;', 'end', 'endmodule'], 'sim.sv')
  let s:out = system('iverilog -g2012 -s ' . s:top . ' -s stop -o sim.vvp dut.sv sim.sv && vvp sim.vvp')
  call TMatch(s:out, 'counted 1', 'RSTB: the DUT runs')
else
  call TNote('simulation SKIPPED (no iverilog)')
endif
call TDone('test_cvnew_tb_resets')
