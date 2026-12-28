module kid (clk, d, q, flag);
  parameter W = 8;
  localparam FW = W / 2;
  input clk;
  input [W-1:0] d;
  output [W-1:0] q;
  output [FW-1:0] flag;
  reg [W-1:0] q;
  always @(posedge clk) q <= d;
  assign flag = q[FW-1:0];
endmodule
