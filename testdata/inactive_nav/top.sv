module top (
  input  logic clk,
  output logic q
);
  logic sig_a;
  assign q = sig_a;
`ifdef ASSERT_ON
  assert property (@(posedge clk) sig_a |-> not_declared);
`endif
  assign sig_a = missing;
endmodule
