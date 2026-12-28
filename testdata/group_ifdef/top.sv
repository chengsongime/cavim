module MID (
    input  wire clk,
    output wire busy
);
`ifdef PERF
    wire [3:0] hits;
`endif

    LEAF U_LEAF (
        .clk (clk),
`ifdef PERF
        .perf_hits (hits),
`endif
        .busy (busy)
    );
endmodule

module TOP (
    input  wire clk,
    output wire busy
);
    MID U_MID (.clk (clk), .busy (busy));
    SINK U_SINK (.clk (clk));
endmodule

module SAME (input wire clk);
    LEAF U_LEAF (.clk (clk));
    SINK U_EMPTY ();
endmodule

module OPEN (input wire clk);
    LEAF U_LEAF (.clk (clk));
    SINK U_SINK (.clk (clk), .perf_hits ());
endmodule
