// No edit of these lists is right in every reading of the text.
module left (
  input  logic clk_i,
  output logic ov_o
);
  logic dbg;
  cnt u_last (
    .clk_i (clk_i),
    // synopsys translate_off
    .dbg_o (dbg),
    // synopsys translate_on
    .old_o (ov_o)
  );
  cnt u_first (
    .old_o (ov_o)
    // synopsys translate_off
    , .dbg_o (dbg)
    // synopsys translate_on
    , .clk_i (clk_i)
  );
  cnt #(
    .W (2),
    // synopsys translate_off
    .D (3),
    // synopsys translate_on
    .OLD (1)
  ) u_param (
    .clk_i (clk_i)
  );
  `ifdef NETLIST
  netlist u_branch (
    .clk_i (clk_i)
  `else
  cnt u_branch (
    .clk_i (clk_i)
  `endif
  );
endmodule
