module drv_top (input logic i_clk, input logic i_a, output logic o_q);
  always_ff @(posedge i_clk) o_q <= i_a;
  assign o_q = ~i_a;
endmodule
