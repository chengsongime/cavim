" The module of an instance in a file with very many `ifdef or comments: only what is open
" at the module is read closely.  Counted in lines of script, not in seconds: 40,000
" groups took 12 s, and as many lines of script for each group.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = tempname()
call mkdir(s:dir)
let s:head = ['module k_net (', '  input a,', '`ifdef DFT', '  input s,', '`endif', '  output b', ');']
let s:kinds = {
      \ 'groups': '["`ifdef PWR", "  AND2X1 U" . v:val . " (.A(n1), .VDD(VDD));", "`else // PWR", "  AND2X1 U" . v:val . " (.A(n1));", "`endif"]',
      \ 'nested': '["`ifdef A", "`ifndef B", "  AND2X1 U" . v:val . " (.A(n1));", "`elsif C", "`endif", "`endif", "  AND2X1 V (.A(n1), `ifdef PWR .VDD(VDD), `endif .Y(n2));"]',
      \ 'comments': '["  AND2X1 U" . v:val . " (.A(n1), /* c */ .Y(n2)); // a \"", "  AND2X1 #(.P(\"a\\\"\")) V (.Y(n2)); /* synopsys b */"]',
      \ 'synthesis': '["// synopsys translate_off", "  AND2X1 U" . v:val . " (.A(n1));", "// synopsys translate_on"]',
      \ 'modules': '["`ifdef A", "module m" . v:val . " (input a);", "endmodule", "`endif"]',
      \ }

" [what function F returns, how many lines of script that takes].
function! s:ran(F) abort
  let l:log = tempname()
  execute 'profile start' fnameescape(l:log)
  profile func *
  let l:out = a:F()
  profile dump
  profile stop
  let l:ran = 0
  for l:line in readfile(l:log)
    let l:ran += l:line =~# '^\s*\d\+\s\+[0-9. ]\{10,}' ? str2nr(l:line) : 0
  endfor
  return [l:out, l:ran]
endfunction

for [s:name, s:text] in items(s:kinds)
  let s:many = flattennew(map(range(2000), s:text), 1)
  " The module in front of them, with them in it, and behind them.
  let s:front = map(copy(s:head), 'substitute(v:val, "k_net", "k_front_" . s:name, "")')
  let s:behind = map(copy(s:head), 'substitute(v:val, "k_net", "k_behind_" . s:name, "")') + ['  parameter P = 1;', 'endmodule', '`endif']
  call writefile(s:front + (s:name ==# 'modules' ? ['endmodule'] + s:many : s:many + ['endmodule']), s:dir . '/front_' . s:name . '.v')
  call writefile(['`ifndef FPGA'] + (s:name ==# 'modules' ? s:many : ['module x_' . s:name . ';'] + s:many + ['endmodule']) + s:behind, s:dir . '/behind_' . s:name . '.v')
endfor
" Headers and parameters that go on for longer than what is read at first.
let s:body = map(range(9000), '"  AND2X1 U" . v:val . " (.A(n1));"')
call writefile(['module k_wide ('] + map(range(4000), '"  input a" . v:val . ","') + s:head[2:] + s:body + ['endmodule'], s:dir . '/wide.v')
call writefile(['module k_late (', '  input a);'] + s:body + ['`ifdef DFT', '  parameter P = 1;', '`endif'] + s:body + ['endmodule'], s:dir . '/late.v')
call writefile(['module top;', 'endmodule'], s:dir . '/top.sv')
call writefile(['[design]', 'vcode = "design.f"'], s:dir . '/lazyverilog.toml')
call writefile(flattennew(map(keys(s:kinds), '["front_" . v:val . ".v", "behind_" . v:val . ".v"]')) + ['wide.v', 'late.v', 'top.sv'], s:dir . '/design.f')
execute 'edit' fnameescape(s:dir . '/top.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(300)
  if len(filter(cavim#inst#modules(), 'v:val =~# "^k_"')) == 2 * len(s:kinds) + 2 | break | endif
  sleep 100m
endfor
for s:name in keys(s:kinds)
  let [s:header, s:ran] = s:ran({-> cavim#inst#header('k_front_' . s:name, ['a', 'b'])})
  call TEqual(get(s:header, 'ports', {}), {'a': [[]], 's': [[['DFT', 1]]], 'b': [[]]}, s:name . ': the ports')
  call TTrue(s:ran > 100 && s:ran < 4000, s:name . ': lines of script run: ' . s:ran)
  let [s:header, s:ran] = s:ran({-> cavim#inst#header('k_behind_' . s:name, ['a', 'b'])})
  call TEqual(get(s:header, 'ports', {}), {'a': [[['FPGA', 0]]], 's': [[['FPGA', 0], ['DFT', 1]]], 'b': [[['FPGA', 0]]]}, s:name . ': the ports of the one behind')
  call TEqual(get(get(s:header, 'params', {}), 'ports', {}), {'P': [[['FPGA', 0]]]}, s:name . ': and its parameter')
  call TTrue(s:ran > 100 && s:ran < 4000, s:name . ': lines of script run for the one behind: ' . s:ran)
  " The same for an instance in such a file.
  let s:lines = readfile(s:dir . '/behind_' . s:name . '.v')
  let [s:place, s:ran] = s:ran({-> map([len(s:lines) - 1, len(s:lines) - 7, 8, 8, len(s:lines) - 1], 'cavim#inst#place_at(cavim#inst#places(s:lines), v:val, 0)')})
  call TEqual([s:place[0], s:place[1], s:place[4]], [[['FPGA', 0]], [['FPGA', 0], ['DFT', 1]], [['FPGA', 0]]], s:name . ': the places of lines')
  call TTrue(s:ran > 100 && s:ran < 4000, s:name . ': lines of script run for the places: ' . s:ran)
endfor

let s:header = cavim#inst#header('k_wide', map(range(4000), '"a" . v:val') + ['b'])
call TEqual([len(s:header.ports), s:header.ports.a3999, s:header.ports.s, s:header.ports.b], [4002, [[]], [[['DFT', 1]]], [[]]], 'a header of 4,000 lines')
let s:header = cavim#inst#header('k_late', ['a'])
call TEqual([s:header.ports, s:header.params.ports], [{'a': [[]]}, {'P': [[['DFT', 1]]]}], 'a parameter far below the header')

" A line that is too long for the patterns does not make the others slow, and hides nothing.
let s:lines = map(range(2000), '"  AND2X1 U" . v:val . " (.A(n1), /* c */ .Y(n2));"')
let s:lines = ['`ifdef A', '/*', '`endif', '*/'] + s:lines + ['  assign x = {' . repeat('a[1], ', 4000) . 'b}; /* long', '`endif', '*/ `ifdef B', 'x', '`endif']
let [s:places, s:ran] = s:ran({-> cavim#inst#places(s:lines)})
call TTrue(s:ran > 20 && s:ran < 4000, 'a long line: lines of script run: ' . s:ran)
call TEqual(map([-2, -1], 'cavim#inst#place_at(s:places, len(s:lines) + v:val, 0)'), repeat([[['A', 1], ['B', 1]]], 2), 'a long line: the comment that starts in it')
call TEqual(cavim#inst#place_at(s:places, len(s:lines), 0), [['A', 1]], 'a long line: behind it')

" What is not one directive on a line of its own.
let s:lines = ['`ifdef A `ifdef B', 'x', '`endif `else y', 'z', '`endif', '`ifdef', '  C', 'u', '`else // synopsys translate_off', 'v', '`endif', '// synopsys translate_on', 'w',
      \ '`define M(a) \', '  `ifdef D \', '  a', 'q', '`ifdef E', '`else', '`else', 'r', '`endif', 'end']
let s:places = cavim#inst#places(s:lines)
let s:want = {'x': [['A', 1], ['B', 1]], 'z': [['A', 0]], 'u': [['C', 1]], 'v': [['C', 0], ['translate_off', 1]], 'w': [], 'q': [], 'r': [['E', 0]], 'end': []}
for s:order in [sort(keys(s:want)), reverse(sort(keys(s:want)))]
  for s:word in s:order
    call TEqual(cavim#inst#place_at(s:places, index(s:lines, s:word), 0), s:want[s:word], 'the place of ' . s:word)
  endfor
endfor
call TEqual(cavim#inst#place_at(s:places, 0, 8), [['A', 1]], 'between two directives of a line')
call TDone('test_inst_netlist')
