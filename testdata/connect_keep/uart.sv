module uart(
    input  logic i_clk,
    input  logic i_hold,
    output logic o_tx
);
    assign o_tx = !i_hold;
endmodule
