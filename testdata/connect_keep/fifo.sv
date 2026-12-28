module fifo(
    input  logic i_clk,
    input  logic i_push,
    output logic o_full
);
    assign o_full = i_push;
endmodule
