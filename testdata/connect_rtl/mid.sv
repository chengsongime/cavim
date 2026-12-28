module mid (
  input  logic       clk,
  input  logic [7:0] i_bus,
  output logic [7:0] o_out,
  output logic [2:0] o_flag
);
  logic busy;
  cons u_x (.clk (clk), .dat (i_bus), .q (o_flag[0]));
  cons u_y (.clk (clk), .dat (i_bus), .q (o_flag[1]));
  prod u_p (.clk (clk), .dat (o_out));
  assign busy = |i_bus;
  assign o_flag[2] = busy;
endmodule
