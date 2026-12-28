module MID (
    input  wire clk,
    output wire busy
);
    LEAF U_LEAF (
        .clk (clk),
        .busy (busy)
    );
endmodule

module TOP (
    input  wire       clk,
    input  wire [3:0] idle,
    output wire       busy
);
    MID U_MID (
        .clk (clk),
        .busy (busy)
    );
    SINK U_SINK (
        .clk (clk),
        .hits (idle) // without PERF
    );
endmodule

module PAIR (input wire clk, output wire busy);
    LEAF U_LEAF (.clk (clk), .busy (busy));
    SINK U_SINK (.clk (clk));
endmodule
