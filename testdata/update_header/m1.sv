`include "t.svh"
module m1 (
    input  logic clk,
    input  my_t  s,
    output my_t  q
);
    always_ff @(posedge clk) q <= s;
endmodule
