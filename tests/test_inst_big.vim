" :CvInst in a module of 6000 lines, of a module with 600 ports: the way of
" writing `.clk,` is found in one pass (it took 16 s in one of 15000 lines), and
" the end of a header is still found right.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = tempname()
call mkdir(s:dir)
let s:names = map(range(600), '"sig_" . v:val')
call writefile(['module leaf (', '  input wire clk,'] + map(copy(s:names), '"  input wire " . v:val . (v:key < 599 ? "," : "")') + [');', 'endmodule'], s:dir . '/leaf.sv')
call writefile(['[design]', 'vcode = "design.f"'], s:dir . '/lazyverilog.toml')
call writefile(['leaf.sv', 'big.sv'], s:dir . '/design.f')
let s:body = []
for s:i in range(2000)
  let s:body += ['  wire w_' . s:i . ';', '  assign w_' . s:i . ' = clk & sig_' . (s:i % 600) . ';', '']
endfor
call writefile(['module big ('] + ['  input wire clk,'] + map(copy(s:names), '"  input wire " . v:val . (v:key < 599 ? "," : "")') + [');'] + s:body
      \ + ['  other u_other (', '    .clk,', '    .sig_7, .sig_8 , // both', '    .sig_9 (sig_9),', '    .q (a.sig_10)', '  );', '', 'endmodule'], s:dir . '/big.sv')
execute 'edit' fnameescape(s:dir . '/big.sv')
call TTrue(TWaitForServer(), 'server ready')
for s:i in range(150)
  if index(cavim#inst#modules(), 'leaf') >= 0 | break | endif
  sleep 100m
endfor

call cursor(line('$') - 1, 1)
let s:start = reltime()
CvInst leaf
let s:took = reltimefloat(reltime(s:start))
call TTrue(s:took < 4, printf('a big module in a big module: %.1f s', s:took))
let s:new = getline(search('\C^\s*leaf\>', 'nw'), '$')
call TEqual(len(filter(copy(s:new), 'v:val =~# "^\\s*\\.\\w\\+"')), 601, 'every port')
call TEqual(sort(map(filter(copy(s:new), 'v:val =~# "^\\s*\\.\\w\\+\\s*,\\=\\s*$"'), 'matchstr(v:val, "\\w\\+")')), ['clk', 'sig_7', 'sig_8'], 'short where the module writes it short, only there')
call TDone('test_inst_big')
