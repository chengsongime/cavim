module old_src (output reg [7:0] o_r);
endmodule
module old_dst (input [7:0] i_d);
endmodule
module old_a (input clk);
  old_src u_s ();
endmodule
module old_b (clk);
  input clk;
  old_dst u_d ();
endmodule
module old_top (input clk);
  old_a u_a (.clk (clk));
  old_b u_b (.clk (clk));
endmodule
