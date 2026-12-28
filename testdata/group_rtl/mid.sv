module MID (
    input wire clk,
    input wire [3:0] a,
    output wire [3:0] b
);
  assign b = a;
  GEN U_GEN (.clk(clk));
endmodule

module LEAFY ( // no ports of its own
`ifdef SCAN
    input wire se
`endif
);
  wire clk = 0;
  GEN U_GEN (.clk(clk));
endmodule

module WRAP ( // wrapper
    input wire clk);
  GEN U_GEN (.clk(clk));
endmodule
