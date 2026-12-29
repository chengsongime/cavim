module ind_top (input logic i_clk, output logic o_q);
  always_ff @(posedge i_clk) o_q <= undeclared_sig;
endmodule
