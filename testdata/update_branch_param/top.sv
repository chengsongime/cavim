module cnt #(
  parameter D = 8
) (
  input  logic         clk_i,
  output logic         ov_o,
  output logic [D-1:0] cnt_o
);
  assign ov_o = clk_i, cnt_o = {D{clk_i}};
endmodule

module netlist (
  input  logic        clk_i,
  output logic        ov_o,
  output logic [11:0] cnt_o
);
  assign ov_o = clk_i, cnt_o = {12{clk_i}};
endmodule

// CW is declared in the branch, below the place of the wire.
module in_branch (
  input  logic clk_i,
  output logic ov_o
);
  `ifdef NETLIST
  netlist u_x (
  `else
  localparam CW = 12;
  cnt #(.D (CW)) u_x (
  `endif
    .clk_i (clk_i),
    .ov_o (ov_o)
  );
endmodule

module above (
  input  logic clk_i,
  output logic ov_o
);
  localparam CW = 12;
  `ifdef NETLIST
  netlist u_y (
  `else
  cnt #(.D (CW)) u_y (
  `endif
    .clk_i (clk_i),
    .ov_o (ov_o)
  );
endmodule

module plain (
  input  logic clk_i,
  output logic ov_o
);
  localparam CW = 12;
  cnt #(.D (CW)) u_z (
    .clk_i (clk_i),
    .ov_o (ov_o)
  );
endmodule
