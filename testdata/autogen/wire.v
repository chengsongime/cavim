module wire_top (clk, d, o);
  parameter W = 16;
  input clk;
  input [3:0] d;
  output [W-1:0] o;
  wire [1:0] lo,
             hi;
`ifndef SYN
  wire extra;
`endif
  kid #(.W(4)) u_kid (.clk(clk), .d(d), .q(k_q), .flag(k_f));
  assign {hi, lo} = k_q;
  assign o = {4'hA, k_q, 6'd0, k_f};
  wire late;
endmodule
module tb;
  reg clk = 0;
  reg [3:0] d = 9;
  wire [15:0] o;
  wire_top u (clk, d, o);
  initial begin #1 clk = 1; #1 $display("%h", o); end
endmodule
