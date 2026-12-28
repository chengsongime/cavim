module uart(
    input  logic i_clk,
    input  logic i_hold,
    input  logic i_alt,
    output logic o_tx
);
    assign o_tx = !(i_hold | i_alt);
endmodule
