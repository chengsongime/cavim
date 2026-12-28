module core(
    input  logic i_clk,
    input  logic i_valid,
    output logic o_busy
);
    logic w_full;
    fifo u_fifo (
        .i_clk  (i_clk),
        .i_push (i_valid),
        .o_full (w_full)
    );
    assign o_busy = w_full;
endmodule
