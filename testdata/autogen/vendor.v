module vendor_top (input clk, output [7:0] o);
  vendor_ip u_ip (.clk(clk), .q(ip_q));
  assign o = ip_q;
endmodule
