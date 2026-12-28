`timescale 1ns/1ps
// The width goes through another parameter, a localparam and a function of these.
package heads_pkg;
  localparam int PW = 4;
endpackage

module deep_src #(
  parameter int W = 8,
  parameter int D = 2,
  parameter int BW = W / 2,
  localparam int SW = BW * 2 - D * 0
) (
  input  logic                      clk_i,
  output logic [BW-1:0]             m_strb_o,
  output logic [SW-1:0]             m_data_o,
  output logic [1:0]                m_resp_o,
  output logic [heads_pkg::PW-1:0]  m_user_o,
  output logic                      m_valid_o
);
  assign {m_strb_o, m_data_o, m_resp_o, m_user_o} = '0;
  assign m_valid_o = clk_i;
endmodule

module deep_dst #(
  parameter int W = 8,
  parameter int D = 2,
  parameter int BW = W / 2,
  localparam int SW = BW * 2 - D * 0
) (
  input logic                      clk_i,
  input logic [BW-1:0]             s_strb_i,
  input logic [SW-1:0]             s_data_i,
  input logic [1:0]                s_resp_i,
  input logic [heads_pkg::PW-1:0]  s_user_i,
  input logic                      s_valid_i
);
endmodule

// Ports below the header; the localparams are in the body.
`define HALF(x) ((x) / 2)
module old_src (clk_i, m_data_o, m_strb_o, m_keep_o, m_kind_o, m_valid_o);
  parameter W = 8;
  parameter D = 2;
  typedef logic [W-1:0] data_t;
`ifndef A
  localparam L = $bits (data_t);
`else
  localparam L = $bits (data_t);
`endif
  localparam /* of D */ K = D + 2;
  localparam S = `HALF(8);
  input clk_i;
  output [L-1:0] m_data_o;
  output [S-1:0] m_strb_o;
  output [K-1:0] m_keep_o;
  output [1:0] m_kind_o;
  output m_valid_o;
  assign {m_data_o, m_strb_o, m_keep_o, m_kind_o} = 0;
  assign m_valid_o = clk_i;
endmodule

module old_dst (
  input logic       clk_i,
  input logic [3:0] s_data_i,
  input logic [3:0] s_strb_i,
  input logic [3:0] s_keep_i,
  input logic [1:0] s_kind_i,
  input logic       s_valid_i
);
endmodule

// The name and the whole list on one line.
module one_param (input logic clk_i);
  vsrc #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_src (.clk_i (clk_i));
  vdst #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_dst (.clk_i (clk_i));
endmodule

// The same for an export.
module one_param_exp (  input logic clk_i);
  vsrc #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_src (.clk_i (clk_i));
endmodule

module one_type (input logic clk_i);
`ifdef A
  src_bb
`else
  src
`endif
  u_src (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

module one_type_exp (  input logic clk_i);
`ifdef A
  src_bb
`else
  src
`endif
  u_src (.clk_i (clk_i));
endmodule

module one_mid_m #(parameter int W = 8) (input logic clk_i);
  vsrc #(.W (W)) u_src (.clk_i (clk_i));
endmodule

module one_mid (input logic clk_i);
  one_mid_m #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_mid (.clk_i (clk_i));
  vdst #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_dst (.clk_i (clk_i));
endmodule

// A `;` in a comment, in a string and behind another item.
module one_semicolon (input logic clk_i);
  initial $display ("a; b"); src_bb u_bb (.clk_i (clk_i)); /* c; */
`ifdef A
  src_bb // the ; of it
`else
  src
`endif
  /* its
     name; */ u_src (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// The item in front ends on the line of the name.
module one_behind (input logic clk_i);
  wire t;
`ifdef A
  assign t = 1'b0;
`else
  assign t =
    1'b1
`endif
  ; src u_src (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// No names of parameters.
module ordered (input logic clk_i);
  vsrc #(4
`ifdef A
   *2
`endif
  ) u_src (.clk_i (clk_i));
  vdst #(4
`ifdef A
   *2
`endif
  ) u_dst (.clk_i (clk_i));
endmodule

// The branches end inside the parameters.
module param_tail (input logic clk_i);
`ifdef A
  vsrc #(.W (8)
`else
  vsrc #(.W (4)
`endif
  ) u_src (.clk_i (clk_i));
`ifdef A
  vdst #(.W (8
`else
  vdst #(.W (4
`endif
  )) u_dst (.clk_i (clk_i));
endmodule

// Another instance in one branch.
module param_behind (input logic clk_i);
  vsrc
`ifdef A
  #(.W (8)) u_x (.clk_i (clk_i)),
`else
  #(.W (4))
`endif
   u_src (.clk_i (clk_i));
  vdst #(.W (4)) u_dst (.clk_i (clk_i));
endmodule

// Parameters in brackets in front of an `ifdef before the list.
module split_param_name (input logic clk_i);
  vsrc #(.W (4)) u_src
`ifdef A
  (.m_valid_o (),
`else
  (
`endif
   .clk_i (clk_i));
  vdst #(.W (4)) u_dst (.clk_i (clk_i));
endmodule

// What looks like a second W and is none.
module no_second (input logic clk_i);
  localparam int W = 4;
`ifdef A
  if (W < 1) $error ("bad W = %0d", W);
  initial $display ("W = %0d", W);
  /* only
   * W = 4
   * localparam W = 5; */
  // localparam W = 6;
  function automatic int f (input int x);
    int W;
    W = x;
    return W;
  endfunction
  if (1) begin : g
    localparam int W = 9;
  end
  vsrc #(.W (3)) u_other (.clk_i (clk_i));
`endif
  vsrc #(.W (W)) u_src (.clk_i (clk_i));
  vdst #(.W (W)) u_dst (.clk_i (clk_i));
endmodule

module no_second_mid_m #(parameter int W = 8) (input logic clk_i);
  vsrc #(.W (W)) u_src (.clk_i (clk_i));
endmodule

module no_second_mid (input logic clk_i);
  localparam int W = 4;
`ifndef A
  initial $display ("W = %0d", W);
`endif
  no_second_mid_m #(.W (W)) u_mid (.clk_i (clk_i));
  vdst #(.W (W)) u_dst (.clk_i (clk_i));
endmodule

// A second W: the `=` in another line, behind a comment, in a list.
module second_lines (input logic clk_i);
`ifndef A
  localparam int
    W = 4;
`endif
`ifdef A
  localparam int
    W
    = 8;
`endif
  vsrc #(.W (W)) u_src (.clk_i (clk_i));
  vdst #(.W (W)) u_dst (.clk_i (clk_i));
endmodule

module second_list (input logic clk_i);
`ifndef A
  localparam int X = 1, W = 4;
`endif
`ifdef A
  localparam int X = (1 == 1) ? 1 : 2, // one
    W /* two */ = 8;
`endif
  vsrc #(.W (W)) u_src (.clk_i (clk_i));
  vdst #(.W (W)) u_dst (.clk_i (clk_i));
endmodule

module second_param (input logic clk_i);
`ifndef A
  localparam int W = 4;
`endif
`ifdef A
  parameter W = 8;
`endif
  vsrc #(.W (W)) u_src (.clk_i (clk_i));
  vdst #(.W (W)) u_dst (.clk_i (clk_i));
endmodule

// Only D is not the same: SW names it.
module deep_other (input logic clk_i);
  deep_src #(
`ifdef A
    .D (3), .W (4)
`else
    .W (4)
`endif
  ) u_src (.clk_i (clk_i));
  deep_dst #(
`ifdef A
    .D (3), .W (4)
`else
    .W (4)
`endif
  ) u_dst (.clk_i (clk_i));
endmodule

// BW and SW come from W.
module deep_same (input logic clk_i);
  deep_src #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_src (.clk_i (clk_i));
  deep_dst #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_dst (.clk_i (clk_i));
endmodule

// A localparam from W, one from D, one from a macro.
module body (input logic clk_i);
  old_src #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_src (.clk_i (clk_i));
  old_dst u_dst (.clk_i (clk_i));
endmodule

// One parameter only in one branch.
module some (input logic clk_i);
  deep_src #(
    .W (4)
`ifdef A
    , .D (2)
`endif
  ) u_src (.clk_i (clk_i));
  deep_dst #(.W (4)) u_dst (.clk_i (clk_i));
endmodule

// What the module between gives on.
module deep_mid_m #(parameter int W = 8, parameter int D = 2) (input logic clk_i);
  localparam int H = W;
  deep_src #(.W (H)) u_src (.clk_i (clk_i));
endmodule

module deep_mid (input logic clk_i);
  deep_mid_m #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_mid (.clk_i (clk_i));
  deep_dst #(.W (4)) u_dst (.clk_i (clk_i));
endmodule

module deep_mid_other_m #(parameter int W = 8, parameter int D = 2) (input logic clk_i);
  localparam int H = W;
  deep_src #(.W (H)) u_src (.clk_i (clk_i));
endmodule

module deep_mid_other (input logic clk_i);
  deep_mid_other_m #(
`ifdef A
    .W (4), .D (3)
`else
    .W (4), .D (4)
`endif
  ) u_mid (.clk_i (clk_i));
  deep_dst #(.W (4)) u_dst (.clk_i (clk_i));
endmodule

// An export of the same.
module deep_exp (  input logic clk_i);
  deep_src #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_src (.clk_i (clk_i));
endmodule

// Two `ifdef of one macro.
module twice_a (input logic clk_i);
`ifdef A
  deep_src #(
`else
  deep_src #(.D (3),
`endif
`ifdef A
    .D (3),
`endif
    .W (4)
  ) u_src (.clk_i (clk_i));
  deep_dst #(.W (4)) u_dst (.clk_i (clk_i));
endmodule

// The range of a parameter: $bits of it has it, and it cuts the value.
module cut_src #(
  parameter int W = 4,
  parameter logic [W-1:0] N = '1, L = '1,
  parameter logic [3:0] K = 4
) (
  input  logic                clk_i,
  output logic [$bits(N)-1:0] m_data_o,
  output logic [L-1:0]        m_strb_o,
  output logic [K-1:0]        m_keep_o
);
endmodule

module cut_dst (
  input logic       clk_i,
  input logic [3:0] s_data_i,
  input logic [14:0] s_strb_i,
  input logic [3:0] s_keep_i
);
endmodule

module cut (input logic clk_i);
  cut_src #(
`ifdef A
    .W (8)
`else
    .W (4)
`endif
  ) u_src (.clk_i (clk_i));
  cut_dst u_dst (.clk_i (clk_i));
endmodule
