module SINK (
    input wire       clk,
    input wire [3:0] perf_hits,
`ifndef PERF
    input wire       perf_idle,
`else
    input wire       perf_miss,
`endif
    input wire       perf_any
);
endmodule
