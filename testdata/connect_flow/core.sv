module core(
    input  logic i_clk,
    input  logic i_valid,
    output logic o_busy
);
    logic w_full;
    logic w_empty;
    fifo u_fifo (
        .i_clk   (i_clk),
        .i_push  (i_valid),
        .o_full  (w_full),
        .o_empty (w_empty)
    );
    assign o_busy = w_full & ~w_empty;
endmodule
