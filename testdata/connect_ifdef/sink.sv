module SINK (
    input wire       clk,
`ifdef DBG
    input wire [3:0] dbg_hits,
`endif
    input wire [3:0] hits
);
endmodule
