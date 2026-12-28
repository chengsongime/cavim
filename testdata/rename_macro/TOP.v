`include "def.vh"
module TOP (input clk, input rstn, input en, input [3:0] a, output [3:0] q, output g);
`STAGE(q, plus1(a));
assign g = `ENABLED;
function [3:0] plus1;
  input [3:0] x;
  begin
    plus1 = x + 4'd1;
    if (x == 4'd3) plus1[0] = 1'b0;
  end
endfunction
`ifdef ASSERT_ON
`define RST rstn
CHK u_c1 (clk, `RST, a[0]);
`undef RST
`endif
endmodule
module USER (input clk, input rst, input alt);
CHK u_c3 (`CONN (clk), .rst(rst), .ok(1'b1));
CHK u_c4 (`CONN (clk), `PAIR (rst));
`ifdef EXTRA
wire en = alt, y = `MAYBE;
`endif
endmodule
module OTHER (input clk, input rstn, input a);
`ifdef ASSERT_ON
`define RST rstn
CHK u_c2 (clk, `RST, a);
`undef RST
`endif
endmodule
