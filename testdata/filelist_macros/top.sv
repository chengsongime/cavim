module top (
    input  logic              clk,
    input  logic [`REG_W-1:0] d,
    output logic [`REG_W-1:0] q
);
    `FLOP(q, d)
    `LEAF(u_leaf)
endmodule
