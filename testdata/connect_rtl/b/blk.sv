module blk_b (
  input  logic clk,
  output logic q
);
  cons u_cons (
    .clk (clk),
    .q   (q)
  );
endmodule
