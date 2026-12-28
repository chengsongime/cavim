module timer (
  input  logic clk_i,
  input  logic en_i,
  output logic expired_o,
  output logic overflow_o
);
  assign expired_o = clk_i & en_i;
  assign overflow_o = 1'b0;
endmodule
