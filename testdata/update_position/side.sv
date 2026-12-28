module SIDE (
    input  logic       clk,
    input  logic [7:0] a,
    output logic [7:0] b,
    output logic [7:0] c
);
    FIFO u_pos0 (clk, a, b);
    FIFO u_pos1 (clk, b, c);
endmodule
