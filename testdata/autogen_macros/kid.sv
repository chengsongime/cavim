`include "defs.vh"
module kid #(
    parameter W = 8,
    parameter N = 4,
    parameter SZ = `CLOG2(N+1)
) (
    input  wire              clk,
    input  wire [W-1:0]      a,
    output wire [SZ-1:0]     cnt,
    output wire [`UP(N)-1:0] upn,
    output wire              rdy
);
    assign cnt = '0;
    assign upn = '0;
    assign rdy = clk;
endmodule

interface bus_if;
    logic v;
    logic r;
endinterface

module arb #(
    parameter NO = 1
) (
    output wire [NO-1:0][7:0] o
);
    assign o = '0;
endmodule
