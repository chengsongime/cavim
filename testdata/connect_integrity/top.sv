module top(
    input  logic i_clk,
    input  logic i_valid,
    output logic o_hi,
    output logic o_tx
);
    core u_core (
        .i_clk   (i_clk),
        .i_valid (i_valid),
        .o_hi    (o_hi)
    );
    sys u_sys (
        .i_clk (i_clk),
        .o_tx  (o_tx)
    );
endmodule
