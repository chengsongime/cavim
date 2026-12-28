`include "def.vh"
module TOP import CFG::*; (output logic [CNT_W-1:0] cnt);
  assign cnt = `ALL_ONES;
`ifdef WIDE
  localparam CNT_W = 3;
  LIB #(.CNT_W(CNT_W)) u_lib (.cnt('0));
`endif
endmodule
