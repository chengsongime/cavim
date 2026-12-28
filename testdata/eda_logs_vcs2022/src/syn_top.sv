module syn_top (input logic i_clk, output logic o_q);
  always_ff @(posedge i_clk) o_q <= 1'b1
endmodule
