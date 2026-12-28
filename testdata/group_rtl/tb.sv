module TB;
  reg clk = 0;
  wire [3:0] b;
  MID U_DUT (clk, 4'h3, b);
endmodule
