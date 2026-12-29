module leaf (
  input  logic       i_clk,
  input  logic [3:0] i_data,
  input  logic       i_hold,
  output logic [7:0] o_data
);
  always_ff @(posedge i_clk) o_data <= {4'd0, i_data};
endmodule
