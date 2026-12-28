module top(
    input  logic i_clk,
    output logic o_tx
);
    core u_core (
        .i_clk (i_clk)
    );
    uart_tx u_uart (
        .i_clk (i_clk),
        .o_tx  (o_tx)
    );
endmodule
