module fifo(
    input  logic i_clk,
    input  logic i_push,
    output logic o_full,
    output logic o_empty
);
    assign o_full  = i_push;
    assign o_empty = !i_push;
endmodule
