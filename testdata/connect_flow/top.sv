module top(
    input  logic i_clk,
    input  logic i_valid,
    output logic o_busy,
    output logic o_tx
);
    logic w_fifo_empty;
    logic w_spare;
    assign w_fifo_empty = 1'b0;
    assign w_spare = w_fifo_empty;
    core u_core (
        .i_clk   (i_clk),
        .i_valid (i_valid),
        .o_busy  (o_busy)
    );
    sys u_sys (
        .i_clk (i_clk),
        .o_tx  (o_tx)
    );
endmodule
