// A header in an include guard, with ports under `ifdef.
`ifndef ERRCNT_SV
`define ERRCNT_SV
/* module errcnt (
  `ifdef WRONG
  output logic any_err_o,
  `endif */
module errcnt import cfg::*; #(
  parameter int W = 8  // "module errcnt (`ifdef WRONG
) (
  input  logic         clk_i,
`ifdef ERRCNT
  output logic         any_err_o,
  output logic         alarm_o,
`endif
`ifdef WIDE
  output logic [15:0]  sum_o,
`else
  output logic [7:0]   sum_o,
`endif
  output logic [W-1:0] cnt_o
);
  assign sum_o = '0;
  assign cnt_o = {W{clk_i}};
`ifdef ERRCNT
  assign any_err_o = clk_i;
  assign alarm_o   = clk_i;
`endif
endmodule
`endif
