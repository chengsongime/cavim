module LEAF (
    input  wire       clk,
`ifdef PERF
    output wire [3:0] perf_hits,
`endif
    output wire       busy
);
`ifdef PERF
    assign perf_hits = 4'd1;
`endif
    assign busy = clk;
endmodule
