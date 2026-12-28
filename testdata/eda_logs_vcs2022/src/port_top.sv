module port_top (input logic i_clk, input logic [3:0] i_d, output logic [7:0] o_q);
  leaf u_leaf (.i_clk(i_clk), .i_data(i_d), .i_hold(1'b0), .o_data(o_q), .o_nope(o_q));
endmodule
