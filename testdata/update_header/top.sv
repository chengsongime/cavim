`include "t.svh"
module top (input logic clk, input my_t a, output my_t y);
    my_t w;
    m1 u_1 (
        .clk (clk),
        .s   (a),
        .q   (w)
    );
    m2 u_2 (
        .clk (clk),
        .s   (w),
        .q   (y)
    );
endmodule
