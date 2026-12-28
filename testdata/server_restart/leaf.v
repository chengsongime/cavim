module leaf (
    input  clk,
    output q
);
  wire n;
  assign n = clk;
  assign q = n;
endmodule
