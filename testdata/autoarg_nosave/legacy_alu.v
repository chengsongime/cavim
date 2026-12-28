// The port list misses op and y: AutoArg on save completes it.
module legacy_alu (clk, a, b);
    input        clk;
    input  [3:0] a;
    input  [3:0] b;
    input  [1:0] op;
    output [3:0] y;
    assign y = op[0] ? a - b : a + b;
endmodule
