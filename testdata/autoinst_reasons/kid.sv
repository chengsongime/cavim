module kid (
  input  logic       clk,
  input  logic [3:0] d,
  output logic [3:0] q,
  output logic       busy
);
  assign q = d;
  assign busy = clk;
endmodule
