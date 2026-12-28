`include "defs.vh"
module top (
    input  wire        clk,
    input  wire [31:0] a
);
    kid #(
        .W (`WORD)
    ) u_kid (
        `TAP (0)
        .clk (clk),
        .a   (a)
    );
endmodule
