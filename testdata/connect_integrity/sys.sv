module sys(
    input  logic i_clk,
    output logic o_tx
);
    uart u_uart (
        .i_clk    (i_clk),
        .i_thresh (4'd0),
        .o_tx     (o_tx)
    );
endmodule
