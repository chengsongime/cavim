module LEAF (
    input  logic clk,
    input  logic busy, hold,
    output logic done
);
    assign done = busy & ~hold & clk;
endmodule
