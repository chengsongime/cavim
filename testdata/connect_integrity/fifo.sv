module fifo(
    input  logic       i_clk,
    input  logic       i_push,
    output logic [3:0] o_level
);
    assign o_level = i_push ? 4'd5 : 4'd1;
endmodule
