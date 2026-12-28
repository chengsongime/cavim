`define AXI(m) input logic m``_valid_i, output logic m``_ready_o,
module macros (
`ifdef AXI_PORT
  `AXI(s)
`endif
  input logic clk_i
);
endmodule
