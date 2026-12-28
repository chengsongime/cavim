// Two versions of a module, and a macro that is defined for one of them only.
`ifdef FPGA
module k_twice (
  input  logic clk_i,
`ifndef ASIC_ONLY
  input  logic scan_i,
`endif
  output logic q_o
);
endmodule
`else
`define ASIC_ONLY
`define NEVER
module k_twice (
  input  logic clk_i,
`ifndef ASIC_ONLY
  input  logic scan_i,
`endif
`ifndef NEVER
  input  logic never_i,
`endif
  output logic q_o
);
endmodule
`endif
