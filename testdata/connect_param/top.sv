module prod #(parameter W = 8) (
  output logic [W-1:0]      dat,
  output logic [1:0][W-1:0] two
);
  assign dat = '1;
  assign two = '1;
endmodule

module cons #(parameter W = 8) (
  input  logic [W-1:0]      dat,
  input  logic [1:0][W-1:0] two
);
endmodule

module lane #(parameter A = 4, B = 2) (
  input  logic              clk,
  output logic              q
);
  prod #(.W (A * B)) u_prod ();
  cons #(.W (A * B)) u_cons ();
  assign q = clk;
endmodule

module top (
  input  logic       clk,
  output logic [1:0] q
);
  lane #(.A (8)) u_lane0 (.clk (clk), .q (q[0]));
  lane #(.A (16)) u_lane1 (.clk (clk), .q (q[1]));
endmodule
