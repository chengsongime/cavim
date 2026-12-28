module top(
    input  logic i_clk,
    input  logic i_valid,
    output logic o_busy,
    output logic o_tx
);
    core u_core (
        .i_clk   (i_clk),
        .i_valid (i_valid),
        .o_busy  (o_busy)
    );
    uart u_uart (
        .i_clk  (i_clk),
        .i_hold (1'b0),
        .o_tx   (o_tx)
    );
endmodule
