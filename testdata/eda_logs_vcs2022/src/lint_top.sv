module lint_top (
  input  logic        i_clk,
  input  logic        i_unused,
  input  logic [15:0] i_wide,
  output logic        o_flag,
  output logic [7:0]  o_q
);
  logic [7:0] r_q;
  logic [7:0] w_d;
  always_ff @(posedge i_clk) r_q <= i_wide;
  leaf u_leaf (
    .i_clk  (i_clk),
    .i_data (i_wide),
    .o_data (w_d)
  );
  assign o_q = r_q + w_d;
endmodule
