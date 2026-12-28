module leaf_c (
  input  logic clk_i
);
endmodule

module wrap (
  input  logic clk_i
);
  if (1) begin
    leaf_c i_leaf ( .clk_i( clk_i ) );
  end
endmodule
