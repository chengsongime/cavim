// The head of the instance stands in the branches of an `ifdef, its list behind.
module head (
  input logic clk_i
);

  // packages
  import tb_pkg::*;
  import tb_pkg::W,
         sim_pkg::S;  // sizes

  logic [W-1:0] seen;

  // the source
  `ifdef NET
  src u_src (
  `else
  src #(
  ) u_src (
  `endif
    .clk_i ( clk_i ),
    .dbg_o (       )
  );
  dst u_dst (
    .clk_i ( clk_i )
  );
endmodule

// Every connection of the source stands in a branch.
module branches (input logic clk_i);
`ifdef NET
  src u_src (.clk_i (clk_i), .dbg_o ()
`else
  src u_src (.clk_i (clk_i)
`endif
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// The common list goes on with a comma.
module comma (input logic clk_i);
`ifdef NET
  src u_src (.clk_i (clk_i)
`else
  src u_src (.clk_i (clk_i)
`endif
  , .dbg_o ()
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// Empty connections written without the `ifdef of their ports.
module open_pins (input logic clk_i);
  src u_src (.clk_i (clk_i));
  dst u_dst (
    .clk_i     (clk_i),
    .s_any_i   (),
    .s_valid_i ( ),
    .s_data_i  ()
  );
endmodule

// The same, but the whole instance is only there with the macro.
module whole (input logic clk_i);
  src u_src (.clk_i (clk_i));
`ifdef CNT
  dst u_dst (
    .clk_i   (clk_i),
    .s_any_i ()
  );
`endif
endmodule

// Nothing in the list of the sink is there for synthesis.
module region (input logic clk_i);
  // synthesis translate_off
  import sim_pkg::*;
  // synthesis translate_on
  src u_src (.clk_i (clk_i));
  dst u_dst (
    // synthesis translate_off
    .dbg_i (clk_i)
    // synthesis translate_on
  );
endmodule

// The head of the module stands in the branches.
`ifdef NET
module mid (
`else
module mid #(
  parameter int N = 1
) (
`endif
  input logic clk_i
);
  import sim_pkg::*;
  `ifdef NET
  src u_src (
  `else
  src #() u_src (
  `endif
    .clk_i (clk_i)
  );
endmodule

module sim_mid (
  // synthesis translate_off
  input logic clk_i
  // synthesis translate_on
);
  src u_src (.dbg_o ());
endmodule

module region_mid (input logic clk_i);
  src u_src (
    // synthesis translate_off
    .clk_i (clk_i)
    // synthesis translate_on
  );
endmodule

module route (input logic clk_i);
  import tb_pkg::*;
  `ifdef NET
  mid u_mid (
  `else
  mid #(.N (2)) u_mid (
  `endif
    .clk_i (clk_i)
  );
  dst u_dst (.clk_i (clk_i));
  region_mid u_region (.clk_i (clk_i));
  bare_mid u_bare ();
endmodule

module plain_mid (input logic clk_i);
  src u_src (.clk_i (clk_i));
endmodule

module region_route (input logic clk_i);
  plain_mid u_mid (
    // synthesis translate_off
    .clk_i (clk_i)
    // synthesis translate_on
  );
  dst u_dst (.clk_i (clk_i));
endmodule

module open_mid (input logic clk_i);
  src u_src (.clk_i (clk_i));
endmodule

module route_open (input logic clk_i);
  open_mid u_mid (.clk_i (clk_i));
  dst u_open (.clk_i (clk_i), .s_any_i ( ));
endmodule

// A header without a list of ports, in the branches.
`ifdef NET
module bare_mid;
`else
module bare_mid #(
  parameter int N = 1
);
`endif
  src u_src (.dbg_o ());
endmodule

module sim_route (input logic clk_i);
  sim_mid u_sim ();
  dst u_dst (.clk_i (clk_i));
endmodule

// The other branch of the head connects a port of the group already.
module taken (input logic clk_i);
  logic other;
  `ifdef NET
  src u_src (.m_valid_o (other),
  `else
  src #() u_src (
  `endif
    .clk_i (clk_i)
  );
  dst u_dst (.clk_i (clk_i));
endmodule

module taken_mid (input logic clk_i);
  logic other;
  `ifdef NET
  src u_src (.m_valid_o (other),
  `else
  src #() u_src (
  `endif
    .clk_i (clk_i)
  );
endmodule

// The head in the branches, and nothing in the list for synthesis.
module region_head (input logic clk_i);
  `ifdef NET
  src u_src (
  `else
  src #() u_src (
  `endif
    // synthesis translate_off
    .clk_i (clk_i)
    // synthesis translate_on
  );
  dst u_dst (.clk_i (clk_i));
endmodule

// The whole module is only there with the macro.
`ifndef CNT
`else
module whole_module (input logic clk_i);
  src u_src (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i), .s_any_i ());
endmodule
module whole_mid (input logic clk_i);
  src u_src (.clk_i (clk_i), .m_any_o ());
endmodule
module whole_route (input logic clk_i);
  whole_mid u_mid (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i), .s_any_i ());
endmodule
`endif

// Nothing may stand in front of the time unit of a module.
module units (input logic clk_i);
  timeunit 1ns;  // as in the others
  timeprecision 1ps;
  import tb_pkg::*;

  src u_src (.clk_i (clk_i));
  dst u_dst (.clk_i (clk_i));
endmodule
