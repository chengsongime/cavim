module core(
    input  logic i_clk,
    input  logic i_valid,
    output logic o_hi
);
    logic [3:0] w_level;
    fifo u_fifo (
        .i_clk   (i_clk),
        .i_push  (i_valid),
        .o_level (w_level)
    );
    assign o_hi = w_level[2];
endmodule
