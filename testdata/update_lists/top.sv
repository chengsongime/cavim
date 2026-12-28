module cnt #(
  parameter W = 1,
  parameter D = 1
) (
  input  logic       clk_i,
  output logic       ov_o,
  output logic       dbg_o,
  output logic [7:0] cnt_o
);
  assign ov_o = clk_i, dbg_o = clk_i, cnt_o = {8{clk_i}};
endmodule

module netlist (
  input  logic       clk_i,
  output logic       ov_o,
  output logic       dbg_o,
  output logic [7:0] cnt_o
);
  assign ov_o = clk_i, dbg_o = clk_i, cnt_o = {8{clk_i}};
endmodule

// The old connection is in a region, its comma too.
module in_region (
  input  logic clk_i,
  output logic ov_o
);
  logic dbg;
  cnt u_a (
    .clk_i (clk_i)
    // synopsys translate_off
    , .old_o (dbg)
    // synopsys translate_on
    , .ov_o (ov_o)
  );
endmodule

module in_region_open (
  input  logic clk_i,
  output logic ov_o
);
  logic dbg;
  cnt u_b (
    .clk_i (clk_i)
    // synopsys translate_off
    , .old_o ()
    // synopsys translate_on
    , .ov_o (ov_o)
  );
endmodule

// It stands in front of a region, at the end and in the middle.
module before_last (
  input  logic clk_i,
  output logic ov_o
);
  logic dbg;
  cnt u_c (
    .clk_i (clk_i),
    .old_o (ov_o)
    // synopsys translate_off
    , .dbg_o (dbg)
    // synopsys translate_on
  );
endmodule

module before_mid (
  input  logic clk_i,
  output logic ov_o
);
  logic dbg;
  cnt u_d (
    .clk_i (clk_i),
    .old_o (dbg)
    // synopsys translate_off
    , .dbg_o (dbg)
    // synopsys translate_on
    , .ov_o (ov_o)
  );
endmodule

module params (
  input  logic clk_i,
  output logic ov_o
);
  logic dbg;
  cnt #(
    .W (2)
    // synopsys translate_off
    , .OLD (1)
    // synopsys translate_on
    , .D (3)
  ) u_i (
    .clk_i (clk_i),
    .ov_o  (ov_o),
    .dbg_o (dbg)
  );
  cnt #(
    .W (2),
    .OLD (1)
    // synopsys translate_off
    , .D (3)
    // synopsys translate_on
  ) u_j (
    .clk_i (clk_i),
    .ov_o  (),
    .dbg_o ()
  );
endmodule

// The last one goes, its comma is behind the region.
module behind (
  input  logic clk_i,
  output logic ov_o
);
  logic dbg;
  cnt u_e (
    .clk_i (clk_i)
    // synopsys translate_off
    , .dbg_o (dbg)
    // synopsys translate_on
    , .old_o (ov_o)
  );
endmodule

// A region at both ends.
module both (
  input  logic clk_i,
  output logic ov_o
);
  logic dbg;
  cnt u_f (
    // synopsys translate_off
    .dbg_o (dbg),
    // synopsys translate_on
    .clk_i (clk_i)
    // synopsys translate_off
    , .ov_o (ov_o)
    // synopsys translate_on
  );
endmodule

// The list begins inside an `ifdef.
module tb (
  input  logic clk_i,
  output logic ov_o
);
  logic dbg;

  // DUT
  `ifdef NETLIST
  netlist u_g (
  `else
  cnt #(
    .W (2)
  ) u_g (
  `endif
    .clk_i ( clk_i ),
    .ov_o  ( ov_o  ),
    .dbg_o ( dbg   )
  );
endmodule

// The same, and synthesis leaves out the last one.
module tb_region (
  input  logic clk_i,
  output logic ov_o
);
  logic dbg;
  `ifdef NETLIST
  netlist u_h (
  `else
  cnt u_h (
  `endif
    .clk_i (clk_i), // clock
    .ov_o  (ov_o)
    // synopsys translate_off
    , .dbg_o (dbg)
    // synopsys translate_on
  );
endmodule
