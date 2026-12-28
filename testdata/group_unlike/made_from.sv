`timescale 1ns/1ps
// What a parameter or a width is made from is not the same with A and without, or looks
// as if it was not.  vsrc and vdst are in kids.sv.
package only_pkg;
  localparam int OW = 4;
endpackage
package other_pkg;
  localparam int Q = 1;
endpackage
package bus_pkg;
  typedef struct packed {logic [3:0] a;} half_t;
  typedef struct packed {logic [7:0] a;} byte_t;
endpackage
interface plain_if;
  logic a;
endinterface
interface size_if #(parameter int BW = 4) (input logic c);
  logic a;
endinterface
module sizes #(parameter int CW = 4) (
  input logic clk_i
);
endmodule
module tsrc #(parameter type T = logic [7:0]) (
  input  logic clk_i,
  output T     m_data_o,
  output logic m_valid_o
);
  assign m_data_o  = '1;
  assign m_valid_o = clk_i;
endmodule
module mid_w #(parameter int W = 8) (
  input logic clk_i
);
  vsrc #(.W (W)) u_src (
    .clk_i (clk_i)
  );
endmodule

// ── the value begins behind the directive ──
module value_behind (
  input logic clk_i
);
  localparam int W =
`ifdef A
    8
`else
    4
`endif
  ;
  vsrc #(.W (W)) u_src (
    .clk_i (clk_i)
  );
endmodule
module value_part (
  input logic clk_i
);
  localparam int W =
`ifdef A
    2 *
`endif
    4;
  vsrc #(.W (W)) u_src (
    .clk_i (clk_i)
  );
endmodule

// ── `function` and `class` without an end ──
module cover_sample (
  input logic clk_i
);
  covergroup cg with function sample (int x);
    coverpoint x;
  endgroup
`ifdef A
  localparam int W = 8;
`else
  localparam int W = 4;
`endif
  vsrc #(.W (W)) u_src (
    .clk_i (clk_i)
  );
endmodule
module text_function (
  input logic clk_i
);
  initial $display("a \
   function b", 1);
`ifdef A
  localparam int W = 8;
`else
  localparam int W = 4;
`endif
  vsrc #(.W (W)) u_src (
    .clk_i (clk_i)
  );
endmodule
`define END_F endfunction
// Nobody knows where this function ends.
module macro_end (
  input logic clk_i
);
  function automatic int one ();
    return 1;
  `END_F
`ifdef A
  localparam int W = 8;
`else
  localparam int W = 4;
`endif
  vsrc #(.W (W)) u_src (
    .clk_i (clk_i)
  );
endmodule
module branch_function (
  input logic clk_i
);
`ifdef NEVER
  function void old_f;
`endif
`ifdef A
  localparam int W = 8;
`else
  localparam int W = 4;
`endif
  vsrc #(.W (W)) u_src (
    .clk_i (clk_i)
  );
endmodule
virtual interface plain_if unit_v;
`ifdef NEVER
  class broken;
`endif
module unit_words (
  input logic clk_i
);
`ifdef A
  localparam int W = 8;
`else
  localparam int W = 4;
`endif
  vsrc #(.W (W)) u_src (
    .clk_i (clk_i)
  );
endmodule
module cover_kid #(parameter int W = 8, parameter int D = 4) (
  input  logic         clk_i,
  output logic [D-1:0] m_data_o,
  output logic         m_valid_o
);
  covergroup cs with function sample (logic v);
    coverpoint v;
  endgroup
  assign m_data_o  = '1;
  assign m_valid_o = clk_i;
endmodule
module cover_same (
  input logic clk_i
);
  cover_kid #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_src (
    .clk_i (clk_i)
  );
endmodule

// ── not proved: a function with an `ifdef, a net, what is in another scope ──
module fn_if (
  input logic clk_i
);
  function automatic int calc(int x);
`ifdef A
    return 8 + 0 * x;
`else
    return 4 + 0 * x;
`endif
  endfunction
  vsrc #(.W (calc(1))) u_src (
    .clk_i (clk_i)
  );
  vdst #(.W (calc(1))) u_dst (
    .clk_i (clk_i)
  );
endmodule
module fn_two (
  input logic clk_i
);
`ifdef A
  function automatic int calc(int x); return 8 + 0 * x; endfunction
`else
  function automatic int calc(int x); return 4 + 0 * x; endfunction
`endif
  vsrc #(.W (calc(1))) u_src (
    .clk_i (clk_i)
  );
  vdst #(.W (calc(1))) u_dst (
    .clk_i (clk_i)
  );
endmodule
module fn_local (
  input logic clk_i
);
  function automatic int calc(int x);
`ifdef A
    return 8 + 0 * x;
`else
    return 4 + 0 * x;
`endif
  endfunction
  localparam int LW = calc(1);
  vsrc #(.W (LW)) u_src (
    .clk_i (clk_i)
  );
endmodule
module net_bits (
  input logic clk_i
);
`ifdef A
  wire [7:0] bus;
`else
  wire [3:0] bus;
`endif
  vsrc #(.W ($bits(bus))) u_src (
    .clk_i (clk_i)
  );
  vdst #(.W ($bits(bus))) u_dst (
    .clk_i (clk_i)
  );
endmodule
module net_local (
  input logic clk_i
);
`ifdef A
  wire [7:0] bus;
`else
  wire [3:0] bus;
`endif
  localparam int BW = $bits(bus);
  vsrc #(.W (BW)) u_src (
    .clk_i (clk_i)
  );
endmodule
module net_type (
  input logic clk_i
);
`ifdef A
  wire [7:0] bus;
`else
  wire [3:0] bus;
`endif
  tsrc #(.T (type(bus))) u_src (
    .clk_i (clk_i)
  );
endmodule
module port_bits (
  input logic clk_i,
`ifdef A
  input logic [7:0] bus_i
`else
  input logic [3:0] bus_i
`endif
);
  vsrc #(.W ($bits(bus_i))) u_src (
    .clk_i (clk_i)
  );
  vdst #(.W ($bits(bus_i))) u_dst (
    .clk_i (clk_i)
  );
endmodule
module member_bits (
  input logic clk_i
);
`ifdef A
  bus_pkg::byte_t bus;
`else
  bus_pkg::half_t bus;
`endif
  vsrc #(.W ($bits(bus.a))) u_src (
    .clk_i (clk_i)
  );
endmodule
module other_param (
  input logic clk_i
);
  sizes #(
`ifdef A
    .CW (8)
`else
    .CW (4)
`endif
  ) u_cfg (
    .clk_i (clk_i)
  );
  vsrc #(.W (u_cfg.CW)) u_src (
    .clk_i (clk_i)
  );
endmodule
module if_param (
  input logic clk_i
);
  size_if #(
`ifdef A
    .BW (8)
`else
    .BW (4)
`endif
  ) bus (
    .c (clk_i)
  );
  vsrc #(.W (bus.BW)) u_src (
    .clk_i (clk_i)
  );
endmodule
module class_param (
  input logic clk_i
);
  class sizes_c;
`ifdef A
    localparam int CW = 8;
`else
    localparam int CW = 4;
`endif
  endclass
  vsrc #(.W (sizes_c::CW)) u_src (
    .clk_i (clk_i)
  );
endmodule
module fn_mid_m (
  input logic clk_i
);
  function automatic int calc(int x);
`ifdef A
    return 8 + 0 * x;
`else
    return 4 + 0 * x;
`endif
  endfunction
  vsrc #(.W (calc(1))) u_src (
    .clk_i (clk_i)
  );
endmodule
module fn_mid (
  input logic clk_i
);
  fn_mid_m u_mid (
    .clk_i (clk_i)
  );
endmodule
module net_mid (
  input logic clk_i
);
`ifdef A
  wire [7:0] bus;
`else
  wire [3:0] bus;
`endif
  mid_w #(.W ($bits(bus))) u_mid (
    .clk_i (clk_i)
  );
endmodule

// ── the pin stands in an `ifdef of an `ifdef that is off ──
module nested_pin (
  input  logic       clk_i,
  output logic [3:0] mon_o
);
  vsrc #(.W (4)) u_src (
`ifdef B
`ifdef C
    .m_data_o (mon_o),
`endif
`endif
    .clk_i (clk_i)
  );
  vdst #(.W (4)) u_dst (
    .clk_i (clk_i)
  );
endmodule

// ── the module of the instance itself has two of them ──
module own_param_kid #(
`ifdef A
  parameter int DW = 8
`else
  parameter int DW = 4
`endif
) (
  input  logic          clk_i,
  output logic [DW-1:0] m_data_o,
  output logic          m_valid_o
);
  assign m_data_o  = '1;
  assign m_valid_o = clk_i;
endmodule
module own_param (
  input logic clk_i
);
  own_param_kid u_src (
    .clk_i (clk_i)
  );
endmodule
module own_second_kid #(
  parameter int D = 1,
`ifdef A
  parameter int DW = 8
`else
  parameter int DW = 4
`endif
) (
  input  logic          clk_i,
  output logic [DW-1:0] m_data_o,
  output logic          m_valid_o
);
  assign m_data_o  = '1;
  assign m_valid_o = clk_i;
endmodule
module own_second (
  input logic clk_i
);
  own_second_kid #(.D (2)) u_src (
    .clk_i (clk_i)
  );
endmodule
module own_value_kid #(
  parameter int DW =
`ifdef A
    8
`else
    4
`endif
) (
  input  logic          clk_i,
  output logic [DW-1:0] m_data_o,
  output logic          m_valid_o
);
  assign m_data_o  = '1;
  assign m_valid_o = clk_i;
endmodule
module own_value (
  input logic clk_i
);
  own_value_kid u_src (
    .clk_i (clk_i)
  );
endmodule
module own_local_kid (clk_i, m_data_o, m_valid_o);
`ifdef A
  localparam DW = 8;
`else
  localparam DW = 4;
`endif
  input clk_i;
  output [DW-1:0] m_data_o;
  output m_valid_o;
  assign m_data_o  = '1;
  assign m_valid_o = clk_i;
endmodule
module own_local (
  input logic clk_i
);
  own_local_kid u_src (
    .clk_i (clk_i)
  );
endmodule

// ── nothing in the `ifdef has to do with the field ──
module import_other (
  input logic clk_i
);
  import only_pkg::*;
`ifdef SVA
  import other_pkg::*;
`endif
  vsrc #(.W (OW)) u_src (
    .clk_i (clk_i)
  );
  vdst #(.W (OW)) u_dst (
    .clk_i (clk_i)
  );
endmodule
module import_fn (
  input logic clk_i
);
`ifdef SVA
  import other_pkg::*;
`endif
  function automatic int twice(int x);
    return x * 2;
  endfunction
  vsrc #(.W (twice(2))) u_src (
    .clk_i (clk_i)
  );
  vdst #(.W (twice(2))) u_dst (
    .clk_i (clk_i)
  );
endmodule
typedef logic [5:0] unit_t;
localparam int UW = 6;
module unit_kid #(parameter int W = 8) (
  input  logic          clk_i,
  output unit_t         m_data_o,
  output logic [UW-1:0] m_copy_o,
  output logic [W-1:0]  m_wide_o,
  output logic          m_valid_o
);
  assign {m_data_o, m_copy_o, m_wide_o} = '1;
  assign m_valid_o = clk_i;
endmodule
module unit_names (
  input logic clk_i
);
  unit_kid #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_src (
    .clk_i (clk_i)
  );
endmodule

// ── a member of a struct, and a name from a header ──
`include "made_from.svh"
module struct_names (
  input logic clk_i
);
  localparam type pair_t = struct packed {logic high; logic [2:0] low;};
`ifdef NEVER
  logic high;
`endif
  vsrc #(.W ($bits(pair_t))) u_src (
    .clk_i (clk_i)
  );
endmodule
module header_name (
  input logic clk_i
);
`ifdef NEVER
  logic high;
`endif
  vsrc #(.W (HEADER_W)) u_src (
    .clk_i (clk_i)
  );
  vdst #(.W (HEADER_W)) u_dst (
    .clk_i (clk_i)
  );
endmodule

// ── a port or a net that is there once, and one made from what is there twice ──
module port_once (
  input logic           clk_i,
  input bus_pkg::half_t bus_i  // its size is that of the field
);
`ifdef NEVER
  logic high;
`endif
  logic [3:0] copy;
  assign copy = {bus_i.a};
  localparam int BW = $bits({bus_i.a});
  vsrc #(.W (BW)) u_src (
    .clk_i (clk_i)
  );
  vdst #(.W ($bits(bus_i))) u_dst (
    .clk_i (clk_i)
  );
endmodule
module net_once (
  input logic clk_i
);
  localparam int NW = 4;
`ifdef NEVER
  logic high;
`endif
  wire [NW-1:0] bus;
  assign bus = '0;
  vsrc #(.W ($bits(bus))) u_src (
    .clk_i (clk_i)
  );
endmodule
module net_shaky (
  input logic clk_i
);
`ifdef A
  localparam int NW = 8;
`else
  localparam int NW = 4;
`endif
  wire [NW-1:0] bus;
  vsrc #(.W ($bits(bus))) u_src (
    .clk_i (clk_i)
  );
endmodule
