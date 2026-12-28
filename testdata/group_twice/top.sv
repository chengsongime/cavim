// A complete instance of the same name in each branch.
module two_mods (input logic clk_i);
`ifdef A
  src_fpga u_src (
    .clk_i (clk_i)
  );
`else
  src u_src (
    .clk_i (clk_i),
    .dbg_o ()
  );
`endif
  dst u_dst (.clk_i (clk_i));
endmodule

// The same for an export.
module two_exp (input logic clk_i);
`ifdef A
  src u_src (
    .clk_i (clk_i)
  );
`else
  src #() u_src (
    .clk_i (clk_i)
  );
`endif
endmodule

// The same in `ifdef blocks of their own.
module sep_blocks (input logic clk_i);
`ifdef A
  src u_src (.clk_i (clk_i));
`endif
`ifdef B
`ifndef A
  src u_src (.clk_i (clk_i));
`endif
`endif
`ifndef A
`ifndef B
  src #() u_src (.clk_i (clk_i));
`endif
`endif
  dst u_dst (.clk_i (clk_i));
endmodule

// The module between, and its instance, stand twice.
module twice_mid_mid (input logic clk_i);
  src u_src (.clk_i (clk_i));
endmodule
module twice_mid (input logic clk_i);
`ifdef A
  twice_mid_mid u_mid (.clk_i (clk_i));
`else
  twice_mid_mid #() u_mid (.clk_i (clk_i));
`endif
  dst u_dst (.clk_i (clk_i));
endmodule

// The name of the instance in comments, strings and paths is no second one.
module names_only (input logic clk_i);
  // src u_src (
  /* `ifdef A
     src u_src (.m_valid_o (x)); */
  wire y;
`ifdef A
  assign y = u_src.dbg_o; // see u_src (the source)
  initial $display ("u_src (%b)", y);
  buf u_buf (y, clk_i);
`endif
  src u_src (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// An empty connection of the port in each branch.
module head_open_both (input logic clk_i);
`ifdef A
  src u_src (
    .m_valid_o (),
`else
  src #() u_src (
    .m_valid_o (),
`endif
    .clk_i (clk_i)
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// The same inside the list.
module list_open_both (input logic clk_i);
  src u_src (
    .clk_i (clk_i),
`ifdef A
    .m_valid_o (),
`else
    .m_valid_o (),
`endif
    .dbg_o ()
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// The other branch connects it.
module lv (input logic clk_i, output logic mon_o);
  src u_src (
    .clk_i (clk_i),
`ifdef A
    .m_valid_o (mon_o),
`else
    .m_valid_o (),
`endif
    .dbg_o ()
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// The empty connection stands in one branch only.
module list_open_one (input logic clk_i);
  src u_src (
    .clk_i (clk_i),
`ifndef A
    .m_valid_o (),
`endif
    .dbg_o ()
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// The same in the head.
module head_open_one (input logic clk_i);
`ifdef A
  src u_src (
`else
  src #() u_src (
    .m_valid_o (),
`endif
    .clk_i (clk_i)
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// An export of a port that is empty in each branch.
module exp_open_both (input logic clk_i);
`ifdef A
  src u_src (.m_valid_o (),
`else
  src #() u_src (.m_valid_o (),
`endif
    .clk_i (clk_i)
  );
endmodule

// The port drives another net in each branch.
module tap_exp (input logic clk_i, output logic q_o);
  logic v, w;
`ifdef A
  src u_src (.m_valid_o (w),
`else
  src #() u_src (.m_valid_o (v),
`endif
    .clk_i (clk_i)
  );
`ifdef A
  assign q_o = w;
`else
  assign q_o = v;
`endif
endmodule

// The same net in each branch, the driver is right for all.
module tap_same_head (input logic clk_i, output logic q_o);
  logic v;
`ifdef A
  src u_src (.m_valid_o (v),
`else
  src #() u_src (.m_valid_o ( v ), // x
`endif
    .clk_i (clk_i)
  );
  assign q_o = v;
endmodule

// The same with two complete instances.
module tap_same_twice (input logic clk_i, output logic q_o);
  logic v;
`ifdef A
  src_fpga u_src (.m_valid_o (v), .clk_i (clk_i));
`else
  src u_src (.clk_i (clk_i), .m_valid_o (v));
`endif
  assign q_o = v;
endmodule

// And with another net in each.
module tap_diff_twice (input logic clk_i, output logic q_o);
  logic v, w;
`ifdef A
  src u_src (.m_valid_o (w), .clk_i (clk_i));
  assign q_o = w;
`else
  src #() u_src (.clk_i (clk_i), .m_valid_o (v));
  assign q_o = v;
`endif
endmodule

// Another net in each branch below the common parent.
module rt_tap_mid (input logic clk_i, output logic q_o);
  logic v, w;
`ifdef A
  src u_src (.m_valid_o (w),
`else
  src #() u_src (.m_valid_o (v),
`endif
    .clk_i (clk_i)
  );
`ifdef A
  assign q_o = w;
`else
  assign q_o = v;
`endif
endmodule
module rtap (input logic clk_i);
  rt_tap_mid u_mid (.clk_i (clk_i), .q_o ());
  dst u_dst (.clk_i (clk_i));
endmodule

// The same inside the list.
module rt_ltap_mid (input logic clk_i, output logic q_o);
  logic v, w;
  src u_src (
`ifdef A
    .m_valid_o (w),
`else
    .m_valid_o (v),
`endif
    .clk_i (clk_i)
  );
`ifdef A
  assign q_o = w;
`else
  assign q_o = v;
`endif
endmodule
module rltap (input logic clk_i);
  rt_ltap_mid u_mid (.clk_i (clk_i), .q_o ());
  dst u_dst (.clk_i (clk_i));
endmodule

// One net in each branch, below the common parent.
module rtap_same_mid (input logic clk_i, output logic q_o);
  logic v;
  src u_src (
`ifdef A
    .m_valid_o (v),
`else
    .m_valid_o (v),
`endif
    .clk_i (clk_i)
  );
  assign q_o = v;
endmodule
module rtap_same (input logic clk_i);
  rtap_same_mid u_mid (.clk_i (clk_i), .q_o ());
  dst u_dst (.clk_i (clk_i));
endmodule

// The driver is connected with the macro only.
module rtap_cond_mid (input logic clk_i, output logic q_o);
  logic v;
  src u_src (
`ifndef A
    .m_valid_o (v),
`endif
    .clk_i (clk_i)
  );
  assign q_o = v;
endmodule
module rtap_cond (input logic clk_i);
  rtap_cond_mid u_mid (.clk_i (clk_i), .q_o ());
  dst u_dst (.clk_i (clk_i));
endmodule

// Two complete headers of one module.
`ifdef A
module exp_two (
  input logic clk_i, input logic a_i
);
`else
module exp_two (
  input logic clk_i
);
`endif
  src u_src (.clk_i (clk_i));
endmodule

// The same for the module between.
`ifdef A
module rt_two_mid (input logic clk_i, input logic a_i);
`else
module rt_two_mid (input logic clk_i);
`endif
  src u_src (
    .clk_i (clk_i)
  );
endmodule
module rt_two (input logic clk_i);
  rt_two_mid u_mid (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// Two headers of the module that gets the wires only.
`ifdef A
module two_hdr_grp (input logic clk_i, input logic a_i);
`else
module two_hdr_grp (input logic clk_i);
`endif
  src u_src (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// Another instance in the same branches connects the ports.
module head_ordinary (input logic clk_i);
  logic buf_valid;
  logic [3:0] buf_data;
`ifdef A
  src u_pre (
    .clk_i     (clk_i),
    .m_valid_o (buf_valid),
    .m_data_o  (buf_data),
    .dbg_o     ()
  );
  src #() u_src (
`else
  assign buf_valid = 1'b0;
  assign buf_data  = 4'd0;
  src u_src (
`endif
    .clk_i (clk_i),
    .dbg_o ()
  );
  dst u_dst (
    .clk_i (clk_i),
    .dbg_i (buf_valid)
  );
endmodule

// The same in the other branch, behind the active one.
module head_pre_second (input logic clk_i);
  logic b;
`ifdef A
  src #() u_src (
`else
  src u_pre (.clk_i (clk_i), .m_valid_o (b), .m_data_o (), .dbg_o ());
  src u_src (
`endif
    .clk_i (clk_i)
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// A member with the name of the port.
module head_member (input logic clk_i);
  struct packed {logic m_valid_o;} st;
  assign st.m_valid_o = 1'b0;
`ifdef A
  src u_src (.dbg_o (),
`else
  logic y;
  assign y = st.m_valid_o;
  src #() u_src (
`endif
    .clk_i (clk_i)
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// The whole module in each branch of an `elsif chain.
`ifdef A
module p_mod_else (input logic clk_i);
  psrc u_src (.clk_i (clk_i), .m_x_o ());
  pdst u_dst (.clk_i (clk_i), .s_x_i ());
endmodule
`elsif B
module p_mod_else (input logic clk_i);
  psrc u_src (.clk_i (clk_i), .m_y_o ());
  pdst u_dst (.clk_i (clk_i), .s_y_i ());
endmodule
`else
module p_mod_else (input logic clk_i);
  psrc u_src (.clk_i (clk_i), .m_z_o ());
  pdst u_dst (.clk_i (clk_i), .s_z_i ());
endmodule
`endif

// A port that is connected in an `ifdef inside the branch that the list opens in.
module scan_first (input logic clk_i, output logic mon_o);
`ifdef A
  src u_src (
`else
  src #() u_src (
`ifdef B
    .m_valid_o (mon_o),
`endif
`endif
    .clk_i (clk_i),
    .dbg_o ()
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// The same for an export.
module scan_exp (input logic clk_i, output logic mon_o);
`ifdef A
  src u_src (
`else
  src #() u_src (
`ifdef B
    .m_valid_o (mon_o),
`endif
`endif
    .clk_i (clk_i),
    .dbg_o ()
  );
endmodule

// An empty connection behind the inner of two `endif.
module between (input logic clk_i);
`ifndef A
`ifdef B
  src u_src (
`else
  src #() u_src (
`endif
    .m_valid_o (),
`else
  src #()  u_src (
`endif
    .clk_i (clk_i)
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// A net there, in an `ifdef of its own.
module between_net (input logic clk_i, output logic mon_o);
`ifndef A
`ifdef B
  src u_src (
`else
  src #() u_src (
`endif
`ifdef C
    .m_valid_o (mon_o),
`endif
`else
  src #()  u_src (
`endif
    .clk_i (clk_i)
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// An instance of the same name in a generate block is another one.
module gen_wrap (input logic clk_i);
`ifdef A
  if (1) begin : g_x
    src u_src (.clk_i (clk_i));
  end
`endif
  src u_src (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule

// The same when both stand in an `ifdef.
module gen_both (input logic clk_i);
`ifdef A
`ifdef B
  if (1) begin : g_x
`else
  if (1) begin : g_y
`endif
    src u_src (.clk_i (clk_i));
  end
`endif
`ifndef C
  always_comb begin end
  src u_src (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
`endif
endmodule

// In the other branch of the same `ifdef it is this instance.
module gen_else (input logic clk_i);
`ifdef A
  if (1) begin : g_x
    src u_src (.clk_i (clk_i));
  end
`else
  src u_src (.clk_i (clk_i));
`endif
  dst u_dst (.clk_i (clk_i));
endmodule

// The same with an `ifdef for each.
module gen_seq (input logic clk_i);
`ifdef A
  if (1) begin : g_x
    src u_src (.clk_i (clk_i));
  end
`endif
`ifndef A
  src u_src (.clk_i (clk_i));
`endif
  dst u_dst (.clk_i (clk_i));
endmodule

// A `;` in front of the `(` of the list.
`ifdef A
module imp_exp import sim_pkg::S; (
  input logic clk_i, input logic a_i,
`else
module imp_exp import sim_pkg::S; (
  input logic clk_i,
`endif
  input logic b_i
);
  src u_src (.clk_i (clk_i));
endmodule

// The same for an instance, all of its list is left out by synthesis.
module toff_same (input logic clk_i);
  logic x; src u_src (
    // synopsys translate_off
    .clk_i (clk_i)
    // synopsys translate_on
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// Two instances of a module that are not alike, its list opens in each branch.
module many #(parameter int W = 8) (input logic clk_i);
`ifdef A
  vsrc #(.W (W)) u_src (
`else
  vsrc #(.W (W))  u_src (
`endif
    .clk_i (clk_i)
  );
  vdst #(.W (W)) u_dst (.clk_i (clk_i));
endmodule
module many_top (input logic clk_i);
  many #(.W (1)) u_1 (.clk_i (clk_i));
  many #(.W (2)) u_2 (.clk_i (clk_i));
  many #(.W (3)) u_3 (.clk_i (clk_i));
  many #(.W (4)) u_4 (.clk_i (clk_i));
endmodule
