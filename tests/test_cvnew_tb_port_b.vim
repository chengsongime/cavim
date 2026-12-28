" The active level of a reset with a letter that is no mark of it (port B, level 2), in
" the testbench of :cvnew and in the drafted .sgdc, and clkok, which is no clock.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden

function! s:ports(names) abort
  return map(copy(a:names), '{"name": v:val, "direction": "input", "bits": 1}')
endfunction
" The resets among a:names that are active low.
function! s:low(names) abort
  return filter(copy(cavim#tb#clocks(s:ports(a:names)).resets), 'cavim#tb#active_low(v:val, a:names)')
endfunction

" ---- names ----
call TEqual(s:low(['rst_l1', 'rst_l2', 'rst_l2_i', 'rst_b0', 'rst_b1', 'rst_x2', 'rst_z0']), [], 'a level, a bank, a lane')
call TEqual(s:low(['rst_l2_n', 'rst_n0', 'rst_ni_0', 'rst1_b', 'rstbar0', 'rst_b_in', 'rst_l_sync']),
      \ ['rst_l2_n', 'rst_n0', 'rst_ni_0', 'rst1_b', 'rstbar0', 'rst_b_in', 'rst_l_sync'], 'marks of active low')
for s:pair in [['rsta', 'rstb'], ['rst_a', 'rst_b'], ['rst_a_i', 'rst_b_i'], ['rst_a_in', 'rst_b_in'], ['rst_a_sync', 'rst_b_sync'], ['rst_rd_a', 'rst_rd_b']]
  call TEqual(s:low(s:pair), [], join(s:pair) . ': the letters of two ports')
endfor
call TEqual(s:low(['rst_a_n', 'rst_b_n']), ['rst_a_n', 'rst_b_n'], 'the n behind them counts')
call TEqual(s:low(['rst_n_a', 'rst_n_b']), ['rst_n_a', 'rst_n_b'], 'and the n before them')
for s:names in [['clka', 'clkb', 'rstb'], ['clka_i', 'clkb_i', 'rstb_i'], ['clk', 'addra', 'addrb', 'rstb']]
  call TEqual(s:low(s:names), [], join(s:names) . ': the reset of port B')
endfor
for s:names in [['clk', 'rstb'], ['clk', 'clkb', 'rstb'], ['clk', 'addra', 'addrb', 'rst_b'], ['clk_a', 'clk_b', 'rst_b']]
  call TEqual(s:low(s:names), [s:names[-1]], join(s:names) . ': active low')
endfor
let s:status = ['clkok', 'clkgood', 'clkstable', 'clkstb', 'clkfail', 'clkerr', 'clkactive', 'clkdetect', 'clkoff', 'clkok_i', 'clkrefok', 'clkloss', 'clk_ok', 'clk_stable', 'clk_active', 'resetok']
call TEqual(cavim#tb#clocks(s:ports(['clk'] + s:status + ['clkoffchip', 'rst_active_low'])),
      \ {'clocks': ['clk', 'clkoffchip'], 'resets': ['rst_active_low']}, 'what tells the state of a clock is none')

" ---- the .sgdc ----
runtime autoload/cavim/eda.vim
let s:sid = matchstr(filter(split(execute('scriptnames'), "\n"), 'v:val =~# "autoload/cavim/eda.vim"')[0], '\d\+')
function! s:draft(names) abort
  return filter(call('<SNR>' . s:sid . '_draft_sgdc', ['TOP', s:ports(a:names)]), 'v:val =~# "^reset"')
endfunction
call TEqual(s:draft(['clka', 'clkb', 'rsta', 'rstb']), ['reset -name rsta -value 1', 'reset -name rstb -value 1'], '.sgdc: ports A and B')
call TEqual(s:draft(['clk_a', 'rst_a_i', 'clk_b', 'rst_b_i']), ['reset -name rst_a_i -value 1', 'reset -name rst_b_i -value 1'], '.sgdc: domains a and b')
call TEqual(s:draft(['clka', 'clkb', 'rstb']), ['reset -name rstb -value 1'], '.sgdc: only port B has a reset')
call TEqual(s:draft(['clk', 'rstb']), ['reset -name rstb -value 0'], '.sgdc: rstb of its own')

" ---- the testbench: every DUT leaves its reset ----
let s:dir = TCopyFixture('cvnew_tb_port_b')
execute 'cd' fnameescape(s:dir)
edit ports.sv
call TTrue(TWaitForServer(), 'server runs')
for s:i in range(100)
  if len(cavim#inst#modules()) >= 4 | break | endif
  sleep 100m
endfor
function! s:tb(name) abort
  execute 'edit' a:name
  call feedkeys("\<Esc>", 'xt')
  call vsnip#deactivate()
  silent write
  return join(getline(1, '$'), "\n")
endfunction
for [s:name, s:want] in [['sdpram', '\.rstb  (\~rst_n)'], ['l2c', '\.rst_l2 (\~rst_n)'], ['abin', "rst_b_in = 1'b1;\\_.*rst_b_in = 1'b0;"]]
  let s:text = s:tb('tb_' . s:name . '.sv')
  call TMatch(s:text, s:want, s:name . ': active high')
  if executable('iverilog') && executable('vvp')
    let s:top = matchstr(s:text, '\C\%(^\|\n\)module \zs\w\+')
    call writefile(filter(split(s:text, "\n"), 'v:val !~# "\\$fsdb"')
          \ + ['module stop;', 'initial #1000 begin', '    $display("runs %0d", ' . s:top . '.runs > 0);', '    $finish;', 'end', 'endmodule'], 'sim.sv')
    let s:out = system('iverilog -g2012 -s ' . s:top . ' -s stop -o sim.vvp ports.sv sim.sv && vvp sim.vvp')
    call TMatch(s:out, 'runs 1', s:name . ': the DUT runs')
  else
    call TNote('simulation SKIPPED (no iverilog)')
  endif
endfor
let s:text = s:tb('tb_pll.sv')
call TFalse(s:text =~# 'CLKSTABLE_PERIOD\|CLKOK_PERIOD', 'PLL: one clock')
call TMatch(s:text, 'clkok *= ', 'PLL: clkok has a start value')
call TDone('test_cvnew_tb_port_b')
