module TOP (
  input logic clk_i,
  input logic d
);
  M_ONE u_one (
    .clk_i(clk_i),
    .one_d(d)
  );
  M_TWO u_two (
    .clk_i(clk_i),
    .two_d(d)
  );
endmodule
