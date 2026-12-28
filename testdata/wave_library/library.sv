// Nothing instantiates this one, and with the default N the loop is too long.
module lib_arbiter #(parameter int N = -1) (input logic clk);
  for (genvar i = 0; unsigned'(i) < unsigned'(N); i++) begin : gen_level
    lib_node u_node (.clk(clk));
  end
endmodule

module lib_node (input logic clk);
  logic node_q;
  always_ff @(posedge clk) node_q <= !node_q;
endmodule
