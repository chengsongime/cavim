module tb;
  logic clk;
  domain i_domain (
    .clk_i ( clk ),
    .exp_o (     )
  );
  wrap i_wrap_a ( .clk_i( clk ) );
  wrap i_wrap_b ( .clk_i( clk ) );
endmodule
