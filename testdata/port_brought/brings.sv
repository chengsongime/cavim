// Its parameters are in an `include file: see there.
`define USE_LOC
module k_brings (
  input  logic clk_i,
  output logic q_o
);
  parameter A = 1;
  `include "brings.svh"
`undef USE_LOC
  `include "late.svh"
endmodule
