`define OWN
module LEAF (
    input  wire       clk,
`ifdef PERF
    output wire [3:0] perf_hits,
    output wire       perf_miss,
`endif
`ifdef OWN
    output wire       own_flag,
`endif
    output wire       perf_any,
    output wire       busy
);
    assign perf_any = clk;
    assign busy = clk;
`ifdef PERF
    assign perf_hits = 4'd1;
    assign perf_miss = clk;
`endif
`ifdef OWN
    assign own_flag = clk;
`endif
endmodule
`undef OWN
