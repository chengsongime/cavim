`include "ports.svh"

// The `ifdef is in an `include file, or around the `define of the macro.
module k_inc (
  input logic clk_i,
  `include "scan_ports.svh"
  output logic q_o
);
endmodule

module k_macro (
  input logic clk_i,
  `SCAN_PORTS
  output logic q_o
);
endmodule

// A macro that no file of the project defines.
module k_lost (
  input logic clk_i,
  `LOST_PORTS
  output logic q_o
);
endmodule

// The same macro with a condition and without.
module k_both (
  input logic clk_i,
  `BUS_PORTS(s, 32)
`ifdef DFT
  `BUS_PORTS(t)
  input logic scan_i,
`endif
  output logic q_o
);
endmodule

// A directive directly in front of the list.
module k_front
`ifdef DFT
  import dft_pkg::*;
`endif
(
  input logic clk_i,
`ifdef DFT
  input logic scan_i,
`endif
  output logic q_o
);
endmodule

// The file defines the macro itself.
`define USE_LOC
module k_own (
  input logic clk_i,
`ifdef USE_LOC
  input logic scan_i,
`endif
  output logic q_o
);
endmodule

// The file defines the macro itself, under a condition.
`ifdef FPGA
`define USE_PLL
`endif
module k_self (
  input logic clk_i,
`ifdef USE_PLL
  input logic lock_i,
`endif
  output logic q_o
);
endmodule

// Parameters in the body.
module k_body (
  input  logic clk_i,
  output logic q_o
);
  parameter A = 1;
`ifdef DFT
  parameter D = 4, E = 5;
`endif
`ifdef FAST
  localparam L = 2;
  function automatic int f(input int x);
    parameter F = 3;
    return x + F;
  endfunction
`endif
endmodule

module k_body95 (clk_i, q_o);
  parameter A = 1;
`ifdef DFT
  parameter [3:0] D = 4;
  parameter E = 5;
`endif
  input clk_i;
  output q_o;
endmodule

module k_param #(
  `include "scan_params.svh"
  parameter A = 1
) (
  input  logic clk_i,
  output logic q_o
);
endmodule

// The name of a parameter from a macro.
module k_name #(
  parameter `INV(A)
`ifdef DFT
  , parameter `INV(D)
`endif
) (
  input  logic clk_i,
  output logic q_o
);
endmodule
