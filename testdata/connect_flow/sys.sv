module sys(
    input  logic i_clk,
    output logic o_tx
);
    logic w_tx;
    uart u_uart (
        .i_clk  (i_clk),
        .i_hold (),
        .i_alt  (1'b0),
        .o_tx   (w_tx)
    );
    assign o_tx = w_tx;
endmodule
