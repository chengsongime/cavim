module sync #(
  parameter int unsigned STAGES = 2,
  parameter bit          INIT   = 1'b0
) (
  input  logic clk_i,
  input  logic serial_i,
  output logic serial_o
);
  assign serial_o = serial_i & clk_i;
endmodule
