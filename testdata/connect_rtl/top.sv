module other (
  input  logic clk,
  output logic q
);
  logic [7:0] link;
  prod u_p (.clk (clk), .dat (link));
  cons u_c (.clk (clk), .dat (link), .q (q));
endmodule

module top (
  input  logic        clk,
  input  logic [7:0]  cur,
  output logic [15:0] q
);
  logic [3:0] slim;
  logic [7:0] own;
`ifdef DBG
  logic       only_dbg;
`endif

  prod u_prod (.clk (clk));
  cons u_one (.clk (clk), .q (q[0]));
  if (1) begin : g_a
    cons u_dup (.clk (clk), .q (q[1]));
  end
  cons u_dup (.clk (clk), .q (q[2])); // see (a);
  cons u_pos (clk, cur, cur, , , , , slim, q[3]);
  prod #(.W (12), .L (3)) u_par (.clk (clk));
  cons #(.W (12), .L (3)) u_pac (.clk (clk), .q (q[4]));
  lane u_lane0 (.clk (clk), .q (q[5]));
  lane u_lane1 (.clk (clk), .q (q[6]));
  mid  u_mid (.clk (clk), .i_bus (cur), .o_flag (q[9:7]));
  prod u_nar (.clk (clk), .dat (slim));
  cons u_free (.clk (clk), .q (q[10]));
  blk_a u_a (.clk (clk));
  blk_b u_b (.clk (clk), .q (q[11]));
  prod u_p (.clk (clk), .dat (own));
  cons u_c (.clk (clk), .dat (own), .alt (own), .q (q[12]));
  other u_other (.clk (clk), .q (q[13]));
  old_top u_old (.clk (clk));
  logic       late;
  assign late   = q[0];
  assign q[15:14] = {late, late};
endmodule
