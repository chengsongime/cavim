`timescale 1ns/1ps
package unit_pkg;
  localparam int W = 4;
endpackage

// The instance has an `ifdef between its name and its list.
module split_name (input logic clk_i, output logic mon_o);
  src u_src
`ifdef A
  (
    .m_valid_o (mon_o),
`else
  (
    .dbg_o (),
`endif
    .clk_i (clk_i)
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// The same for the sink.
module dst_split_name (input logic clk_i);
  src u_src (.clk_i (clk_i));
  dst u_dst
`ifdef A
    ( .s_valid_i (1'b1),
`else
    (
`endif
    .clk_i (clk_i)
  );
endmodule

// The same for an export.
module e_split_name (input logic clk_i, output logic mon_o);
  src u_src
`ifdef A
  (
    .m_valid_o (mon_o),
`else
  (
`endif
    .clk_i (clk_i)
  );
endmodule

// The names in the branches, one list.
module name_end (input logic clk_i);
`ifdef A
  src u_src
`else
  src #() u_src
`endif
    (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// The same for a module between.
module r_split_name_m (input logic clk_i);
  logic mon;
  src u_src
`ifdef A
    (.m_valid_o (mon),
`else
    (
`endif
    .clk_i (clk_i));
endmodule
module r_split_name (input logic clk_i);
  r_split_name_m u_mid
`ifdef A
    (
`else
    (
`endif
    .clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// Other parameters in each branch.
module param_head (input logic clk_i);
`ifdef A
  vsrc #(.W (8)) u_src (
`else
  vsrc #(.W (4)) u_src (
`endif
    .clk_i (clk_i)
  );
`ifdef A
  vdst #(.W (8)) u_dst (
`else
  vdst #(.W (4)) u_dst (
`endif
    .clk_i (clk_i)
  );
endmodule

// The same ones.
module param_mid_split (input logic clk_i, output logic mon_o);
  vsrc #(
`ifdef A
    .W (4)) u_src (
    .m_valid_o (mon_o),
`else
    .W (4)) u_src (
`endif
    .clk_i (clk_i)
  );
  vdst #(.W (4)) u_dst (.clk_i (clk_i));
endmodule

// An `ifdef in the parameters.
module param_split (
  input logic clk_i
);
  vsrc #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_src (
    .clk_i (clk_i));
  vdst #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_dst (
    .clk_i (clk_i));
endmodule

// The same for an export.
module e_param_split (
  input logic clk_i
);
  vsrc #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_src (
    .clk_i (clk_i));
endmodule

// All of the parameters in an `ifdef.
module split_param (input logic clk_i);
  vsrc
`ifdef A
  #(.W (8))
`else
  #(.W (4))
`endif
  u_src (
    .clk_i (clk_i)
  );
  vdst
`ifdef A
  #(.W (8))
`else
  #(.W (4))
`endif
  u_dst (
    .clk_i (clk_i)
  );
endmodule

// Other parameters for the module between, which hands them on.
module r_mid_param_m #(parameter int W = 8) (input logic clk_i);
  vsrc #(.W (W)) u_src (.clk_i (clk_i));
endmodule
module r_mid_param (input logic clk_i);
`ifdef A
  r_mid_param_m #(.W (8)) u_mid (
`else
  r_mid_param_m #(.W (4)) u_mid (
`endif
   .clk_i (clk_i));
`ifdef A
  vdst #(.W (8)) u_dst (
`else
  vdst #(.W (4)) u_dst (
`endif
   .clk_i (clk_i));
endmodule

// And one that has nothing to do with the width.
module mid_m #(parameter int N = 8) (input logic clk_i);
  src u_src (.clk_i (clk_i));
endmodule
module mid (input logic clk_i);
  mid_m
`ifdef A
  #(.N (2))
`endif
  u_mid (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// Another module in each branch.
module type_noport (input logic clk_i);
`ifdef A
  src_bb u_src (
`else
  src u_src (
`endif
    .clk_i (clk_i)
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// The same, with its name alone in the `ifdef.
module type_noport2 (input logic clk_i);
`ifdef A
  src_bb
`else
  src
`endif
  u_src (
    .clk_i (clk_i)
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// The same for an export.
module type_noport_exp (input logic clk_i);
`ifdef A
  src_bb u_src (
`else
  src u_src (
`endif
    .clk_i (clk_i)
  );
endmodule

// The same for the module between.
module mid_type_m (input logic clk_i);
  src u_src (.clk_i (clk_i));
endmodule
module mid_type_n (input logic clk_i);
  src u_src (.clk_i (clk_i));
endmodule
module mid_type (input logic clk_i);
`ifdef A
  mid_type_m u_mid (
`else
  mid_type_n u_mid (
`endif
    .clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// The same module, behind another item.
`define CHK(x) wire chk_``x;
module behind_item (input logic clk_i);
`ifdef A
  `CHK(a)
  src u_src (.dbg_o (),
`else
  /* old; text
     src_bb u_src; */
  (* keep *) src /* no; */ #() u_src (
`endif
    .clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// Behind other instances of the statement.
module multi (input logic clk_i);
  vsrc #(.W (4)) u_a [1:0] (.clk_i (clk_i)),
`ifdef A
      u_b (.clk_i (clk_i)), u_c (.clk_i (clk_i)),
`else
      u_d (.clk_i (clk_i)),
`endif
      u_src (.clk_i (clk_i));
  vdst #(.W (4)) u_dst (.clk_i (clk_i));
endmodule

// Synthesis leaves out an empty connection.
module toff_mid (input logic clk_i);
  src u_src (
    .clk_i (clk_i),
    // synopsys translate_off
    .m_valid_o (),
    // synopsys translate_on
    .dbg_o ()
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// The same for the sink.
module toff_dst (input logic clk_i);
  src u_src (.clk_i (clk_i));
  dst u_dst (
    .clk_i (clk_i),
    // synopsys translate_off
    .dbg_i (1'b0),
    // synopsys translate_on
    .s_data_i ()
    // synopsys translate_off
    , .s_valid_i ()
    // synopsys translate_on
  );
endmodule

// The same for an export.
module e_toff_pin (
  input logic clk_i
);
  src u_src (
    // synopsys translate_off
    .m_valid_o (),
    // synopsys translate_on
    .clk_i (clk_i));
endmodule

// The same below the common parent.
module r_toff_mid_m (input logic clk_i);
  src u_src (
    // synopsys translate_off
    .m_valid_o (),
    // synopsys translate_on
    .clk_i (clk_i));
endmodule
module r_toff_mid (input logic clk_i);
  r_toff_mid_m u_mid (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// Synthesis leaves out the driver.
module e_toff_tap (
  input logic clk_i
);
  // synopsys translate_off
  logic mon;
  // synopsys translate_on
  src u_src (
    // synopsys translate_off
    .m_valid_o (mon),
    // synopsys translate_on
    .clk_i (clk_i));
endmodule

// It leaves out one instance,
module toff_inst (input logic clk_i);
  // synopsys translate_off
  src u_src (.clk_i (clk_i));
  // synopsys translate_on
  dst u_dst (.clk_i (clk_i));
endmodule

// the module between,
module mid_off_m (input logic clk_i);
  src u_src (.clk_i (clk_i));
endmodule
module mid_off (input logic clk_i);
  // synopsys translate_off
  mid_off_m u_mid (.clk_i (clk_i));
  // synopsys translate_on
  dst u_dst (.clk_i (clk_i));
endmodule

// both of them,
module both_off (input logic clk_i);
  // synopsys translate_off
  src u_src (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i), .s_data_i ());
  // synopsys translate_on
endmodule

// the whole module.
// synopsys translate_off
module mod_off (input logic clk_i);
  src u_src (.clk_i (clk_i), .m_data_o ());
  dst u_dst (.clk_i (clk_i));
endmodule
// synopsys translate_on

// One head for simulation, one for synthesis.
module idiom_head (input logic clk_i);
// synopsys translate_off
`ifdef A
  src_bb u_src (
`else
// synopsys translate_on
  src u_src (
// synopsys translate_off
`endif
// synopsys translate_on
    .clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// The same module in both.
module idiom_same (input logic clk_i);
// synopsys translate_off
`ifdef A
  src #() u_src (
`else
// synopsys translate_on
  src u_src (
// synopsys translate_off
`endif
// synopsys translate_on
    .clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// An `ifdef inside the parentheses of a connection.
module inside_split (input logic clk_i, output logic mon_o);
  src u_src (
    .clk_i (clk_i),
    .m_valid_o (
`ifdef A
      mon_o
`endif
    )
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// And in front of them.
module pin_split (input logic clk_i, output logic mon_o);
  src u_src (.clk_i (clk_i),
    .m_valid_o
`ifdef A
      (mon_o)
`else
      ()
`endif
    , .dbg_o ());
  dst u_dst (.clk_i (clk_i));
endmodule

// The same for an export.
module exp_tap (input logic clk_i, output logic mon_o);
  src u_src (.clk_i (clk_i),
    .m_valid_o (
`ifdef A
      mon_o
`endif
    ));
endmodule

// A localparam in two `ifdef blocks.
module lp_both_if (input logic clk_i);
`ifdef A
  localparam int W = 8;
`endif
`ifndef A
  localparam int W = 4;
`endif
  wire a;
  vsrc #(.W (W)) u_src (.clk_i (clk_i));
  vdst #(.W (W)) u_dst (.clk_i (clk_i));
endmodule

// In the branches of one.
module lp_nested (input logic clk_i);
`ifdef A
  `ifdef B
  localparam int W = 8;
  `else
  localparam int W = 6;
  `endif
  wire k;
`else
  localparam int W = 4;
`endif
  vsrc #(.W (W)) u_src (.clk_i (clk_i));
  vdst #(.W (W)) u_dst (.clk_i (clk_i));
endmodule

// A `define in front of the time unit.
module unit_define (input logic clk_i); // the unit
`define XX(a) \
  wire a; \
  wire b;
`undef XX
`ifdef A
`define YY 2 // text
`endif
  timeunit 1ns;
  import unit_pkg::*;
  vsrc #(.W (W)) u_src (.clk_i (clk_i));
  vdst #(.W (W)) u_dst (.clk_i (clk_i));
endmodule
