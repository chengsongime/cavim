`timescale 1ns/1ps
// The parameters of u_src or u_mid are not the same with A and without: only a field
// whose type does not change with them has the same width in both.
package byte_pkg;
  localparam int W = 8;
  typedef logic [W-1:0] data_t;
endpackage
package half_pkg;
  localparam int W = 4;
  typedef logic [W-1:0] data_t;
endpackage
package width_pkg;
  localparam int CW = 4;
endpackage

module wsrc #(parameter int W = 8) (
  input  logic         clk_i,
  output logic [W-1:0] m_data_o,
  output logic         m_valid_o
);
  assign m_data_o  = '1;
  assign m_valid_o = clk_i;
endmodule
module wdst #(parameter int W = 8) (
  input logic         clk_i,
  input logic [W-1:0] s_data_i,
  input logic         s_valid_i
);
endmodule
module bits_src #(parameter type T = logic) (
  input  logic                clk_i,
  output logic [$bits(T)-1:0] m_data_o,
  output logic                m_valid_o
);
  assign m_data_o  = '1;
  assign m_valid_o = clk_i;
endmodule

// The type parameter has the name of what is given to it.
module types_src #(parameter type data_t = logic [7:0], localparam type copy_t = data_t) (
  input  logic                       clk_i,
  output data_t                      m_data_o,
  output copy_t                      m_copy_o,
  output logic [$bits(m_data_o)-1:0] m_bits_o,
  output half_pkg::data_t            m_pkg_o,
  output logic                       m_valid_o
);
  assign {m_data_o, m_copy_o, m_bits_o, m_pkg_o} = '1;
  assign m_valid_o = clk_i;
endmodule
module types (
  input logic clk_i
);
  types_src #(
`ifdef A
    .data_t (byte_pkg::data_t)
`else
    .data_t (half_pkg::data_t)
`endif
  ) u_src (
    .clk_i (clk_i)
  );
endmodule
module types_mid_m #(parameter type data_t = logic [7:0]) (
  input logic clk_i
);
  types_src #(.data_t (data_t)) u_src (
    .clk_i (clk_i)
  );
endmodule
module types_mid (
  input logic clk_i
);
  types_mid_m #(
`ifdef A
    .data_t (byte_pkg::data_t)
`else
    .data_t (half_pkg::data_t)
`endif
  ) u_mid (
    .clk_i (clk_i)
  );
endmodule

// The widths come from all that can stand in a type.
`define FF(c) always @(posedge c) ;
`define LOCAL(name) localparam name = W;
module names_src (clk_i, m_enum_o, m_mac_o, m_if_o, m_fn_o, m_pkg_o, m_valid_o);
  parameter W = 8;
  parameter D = 16;
  localparam AW = $clog2 (D);
  function [AW-1:0] next;
    input [AW-1:0] at;
    next = at + 1;
  endfunction
  enum {E0 = W} state;
  `LOCAL (MW)
`ifdef A
  localparam IW = W;
`else
  localparam IW = 4;
`endif
  input clk_i;
  output [E0-1:0] m_enum_o;
  output [MW-1:0] m_mac_o;
  output [IW-1:0] m_if_o;
  output [AW-1:0] m_fn_o;
  output [half_pkg::W-1:0] m_pkg_o;
  output m_valid_o;
  `FF (clk_i)
  assign {m_enum_o, m_mac_o, m_if_o, m_fn_o, m_pkg_o} = 0;
  assign m_valid_o = clk_i;
endmodule
module names (
  input logic clk_i
);
  names_src #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_src (
    .clk_i (clk_i)
  );
endmodule

module escaped_src #(parameter int \p.w = 8, localparam int \l.w = \p.w ) (
  input  logic             clk_i,
  output logic [\p.w -1:0] m_data_o,
  output logic [\l.w -1:0] m_copy_o,
  output logic             m_valid_o
);
  assign {m_data_o, m_copy_o} = '1;
  assign m_valid_o = clk_i;
endmodule
module escaped (
  input logic clk_i
);
  escaped_src #(
`ifdef A
    .\p.w (8)
`else
    .\p.w (4)
`endif
  ) u_src (
    .clk_i (clk_i)
  );
endmodule

// (Not proved: the package can stand in another file.)
module imported_src import width_pkg::*; #(parameter int W = 8) (
  input  logic          clk_i,
  output logic [CW-1:0] m_data_o,
  output logic          m_valid_o
);
  assign m_data_o  = '1;
  assign m_valid_o = clk_i;
endmodule
module imported (
  input logic clk_i
);
  imported_src #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_src (
    .clk_i (clk_i)
  );
endmodule

// A value in the middle module that is made from its parameter.
module mid_net_m #(parameter int W = 8) (
  input logic clk_i
);
  wire [W-1:0] net;
  // Up to endmodule.
  initial $display ("endmodule");
  localparam int L = $bits (net);
  wsrc #(.W (L)) u_src (
    .clk_i (clk_i)
  );
endmodule
module mid_net (
  input logic clk_i
);
  mid_net_m #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_mid (
    .clk_i (clk_i)
  );
endmodule

// ── defparam ──
module def_both (
  input logic clk_i
);
`ifdef A
  defparam u_src.W = 8;
`else
  defparam u_src.W = 4;
`endif
  wsrc u_src (
    .clk_i (clk_i)
  );
endmodule
module def_one (
  input logic clk_i
);
  wsrc #(.W (4)) u_src (
    .clk_i (clk_i)
  );
`ifdef A
  defparam u_src.W = 8;
`endif
endmodule
module def_mid_m #(parameter int W = 8) (
  input logic clk_i
);
  defparam u_src.W = W;
  wsrc u_src (
    .clk_i (clk_i)
  );
endmodule
module def_mid (
  input logic clk_i
);
  def_mid_m #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_mid (
    .clk_i (clk_i)
  );
endmodule
module def_deep_m (
  input logic clk_i
);
  wsrc u_src (
    .clk_i (clk_i)
  );
endmodule
module def_deep (
  input logic clk_i
);
`ifdef A
  defparam u_mid.u_src.W = 8;
`else
  defparam u_mid.u_src.W = 4;
`endif
  def_deep_m u_mid (
    .clk_i (clk_i)
  );
endmodule
module def_other (
  input logic clk_i
);
`ifdef A
  defparam u_other.W = 8;
`else
  defparam u_other.W = 4;
`endif
  wsrc u_other (
    .clk_i (clk_i)
  );
  wsrc #(.W (4)) u_src (
    .clk_i (clk_i)
  );
endmodule

// ── the same text, another value ──
module same_import (
  input logic clk_i
);
`ifdef A
  import byte_pkg::*;
`else
  import half_pkg::*;
`endif
  wsrc #(.W (W)) u_src (
    .clk_i (clk_i)
  );
  wdst #(.W (W)) u_dst (
    .clk_i (clk_i)
  );
endmodule
module same_type (
  input logic clk_i
);
`ifdef A
  typedef logic [7:0] data_t;
`else
  typedef logic [3:0] data_t;
`endif
  bits_src #(.T (data_t)) u_src (
    .clk_i (clk_i)
  );
endmodule
module same_local (
  input logic clk_i
);
`ifdef A
  localparam int B = 8;
`else
  localparam int B = 4;
`endif
  localparam int W = B * 2;
  wsrc #(.W (W / 2)) u_src (
    .clk_i (clk_i)
  );
endmodule
`ifdef A
`define SAME_W 8
`define SAME_SRC wsrc
`else
`define SAME_W 4
`define SAME_SRC half_src
`endif
module half_src (
  input  logic       clk_i,
  output logic [3:0] m_data_o,
  output logic       m_valid_o
);
  assign m_data_o  = '1;
  assign m_valid_o = clk_i;
endmodule
module same_macro (
  input logic clk_i
);
  wsrc #(.W (`SAME_W)) u_src (
    .clk_i (clk_i)
  );
endmodule
module same_module (
  input logic clk_i
);
  `SAME_SRC u_src (
    .clk_i (clk_i)
  );
endmodule
module same_split (
  input logic clk_i
);
`ifdef A
  localparam int W = 8;
  wsrc #(.W (W)) u_src (
`else
  localparam int W = 4;
  wsrc #(.W (W)) u_src (
`endif
    .clk_i (clk_i)
  );
endmodule
// The wires keep the name.
module same_kept (
  input logic clk_i
);
`ifdef A
  localparam int W = 8;
`else
  localparam int W = 4;
`endif
  wsrc #(.W (W)) u_src (
    .clk_i (clk_i)
  );
  wdst #(.W (W)) u_dst (
    .clk_i (clk_i)
  );
endmodule

// ── W of a function, a task and a class ──
module inner_w (
  input logic clk_i
);
  localparam int W = 4;
  wsrc #(.W (W)) u_src (
    .clk_i (clk_i)
  );
  wdst #(.W (W)) u_dst (
    .clk_i (clk_i)
  );
`ifdef A
  function automatic int three (int x);
    localparam int W = 3;
    return W + x;
  endfunction
  task wait_w;
    localparam int W = 3;
    #(W);
  endtask
  class box #(parameter int W = 3);
    int a;
  endclass
`endif
endmodule

module head_comment (
  input logic clk_i
);
  wsrc #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  )
  /* first;
     second; /* third;
  */ u_src (.clk_i (clk_i));
endmodule
`define LOCAL_W localparam int W = 8;
module macro_w (
  input logic clk_i
);
`ifndef A
  localparam int W = 4;
`endif
`ifdef A
  `LOCAL_W
`endif
  wsrc #(.W (W)) u_src (
    .clk_i (clk_i)
  );
  wdst #(.W (W)) u_dst (
    .clk_i (clk_i)
  );
endmodule
