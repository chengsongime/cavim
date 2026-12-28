// Ways to write a header.
interface bus_if;
  logic v;
  modport slv (input v);
endinterface
`define BYTE logic [7:0]
`define EXTRA(m) \
  input logic m``_a, \
  `ifdef_is_no_directive_here
`ifdef FPGA
module styles (
  input  logic only_fpga_i,
`else
module styles #(
  parameter W = 8,
`ifdef DFT
  parameter D = 1,
`endif
  parameter type t = logic
) (
`endif
  // `ifdef COMMENT
  input  `BYTE [1:0]  always_i, /* `ifdef COMMENT */
`ifdef A
  input  logic        a_i,
  `ifndef B
  input  logic [`ifdef C 1 `else 3 `endif :0] a_not_b_i = W'(1),
  `elsif C
  output `BYTE        a_b_c_o,
  `else
  output logic        a_b_not_c_o,
  `endif
`endif
`ifdef A
  input  logic        same_i,
`else
  output logic        same_i,
`endif
`ifdef B input `else output `endif logic either_io,
`ifdef B
  input  logic        twice_i,
`endif
`ifndef B
`ifdef C
  input  logic        twice_i,
`endif
`endif
  // synopsys translate_off
  output logic        dbg_o,
  // synopsys translate_on
  input .explicit_i (inner),
  bus_if.slv          bus,
  input  logic        last_i
`ifdef DFT
  , input `BYTE scan_i
`else
  , input logic plain_i
`endif
);
  logic inner;
endmodule
