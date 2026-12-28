// The file always defines USE_LOC for its modules, and only for them.
`define USE_LOC
module k_neg (
  input logic clk_i,
`ifndef USE_LOC
  input logic scan_i,
`endif
  output logic q_o
);
endmodule

module k_loc (
  input logic clk_i,
`ifdef USE_LOC
  input logic scan_i,
`ifdef DFT
  input logic test_i,
`endif
`endif
`ifdef DFT
  input logic dft_i,
`endif
  output logic q_o
);
endmodule

// Parameters of the body in `include files.
module k_files (
  input  logic clk_i,
  output logic q_o
);
  parameter A = 1;
  `include "body.svh"
`ifdef DFT
  `include "body_dft.svh"
`endif
endmodule
`undef USE_LOC
