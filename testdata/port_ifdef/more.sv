module more (
  input  logic clk_i,
  output logic q_o
);
  old u_old (
    .clk_i (clk_i),
    .q_o   (q_o)
  );
  macros u_macros (
    .clk_i (clk_i)
  );

endmodule
