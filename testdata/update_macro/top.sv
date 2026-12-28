`define UNUSED_PIN(x) . x ()
`define CLOCK(x) .clk_i(x)
module TOP;
    logic       clk;
    logic [7:0] q;
    UNIT U_LAST (
        .clk_i (clk),      // written out
        `UNUSED_PIN (q_o)
    );
    UNIT U_LINE (.clk_i(clk), `UNUSED_PIN(q_o));
    UNIT U_FIRST (
        `CLOCK(clk),
        .q_o (q)
    );
    UNIT U_ALL (
        `CLOCK(clk),
        `UNUSED_PIN(q_o)
    );
    UNIT U_POS (clk, 1'b0);
endmodule
