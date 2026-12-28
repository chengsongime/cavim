`include "outer.svh"
module top;
    // `ifdef COMMENT_ONLY
`ifdef FEATURE
    localparam int A = `TWICE(`VALUE);
`ifndef FROM_LIST
    logic disabled_inner;
`else
    logic [`BUS-1:0] data;
`endif
`elsif OTHER
    logic disabled_other;
`else
    logic disabled_outer;
`endif
    localparam int B = `VALUE;
`undef VALUE
`define VALUE 7
    localparam int C = `VALUE + `CFG_WIDTH;
    logic ready;
endmodule
