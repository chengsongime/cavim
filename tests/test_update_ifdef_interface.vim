" :CvUpdate of an interface: a port that it has under `ifdef is not stale either.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/lib.vim')
set nomore hidden noswapfile
let s:dir = TCopyFixture('port_ifdef')
call writefile(['interface bus_if (', '  input logic clk_i,', '`ifdef ERRCNT', '  input logic alarm_i,', '`endif', '  input logic rst_ni', ');', 'endinterface'], s:dir . '/bus_if.sv')
call writefile(['module holder (input logic clk_i);', '  bus_if u_bus (', '    .clk_i   (clk_i),', '    .alarm_i (clk_i)', '  );', 'endmodule'], s:dir . '/holder.sv')
call writefile(['bus_if.sv', 'holder.sv'], s:dir . '/design.f')
call writefile(map(readfile(s:dir . '/lazyverilog.toml'), 'v:val =~# "^define" ? "define = []" : v:val'), s:dir . '/lazyverilog.toml')
execute 'edit' fnameescape(s:dir . '/holder.sv')
call TTrue(TWaitForServer(), 'server ready')
call cavim#config_set({'test_selects': [1, 0], 'test_confirms': [1]})
CvUpdate bus_if
call TMatch(execute('messages'), 'CvUpdate bus_if: 1 instance(s) updated', 'updated')
call TEqual(map(getline(3, 5), 'substitute(v:val, "\\s", "", "g")'), ['.clk_i(clk_i),', '.alarm_i(clk_i),', '.rst_ni()'], 'the connection stays, the new port is there')
call TDone('test_update_ifdef_interface')
