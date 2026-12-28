`ifndef GUARD_SV
`define GUARD_SV
module k_guard (
  input logic clk_i,
`ifdef DFT
  input logic scan_i,
`endif
  output logic q_o
);
endmodule
`endif
