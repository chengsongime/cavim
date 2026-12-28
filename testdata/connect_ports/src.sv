module src(
    input  logic       i_clk,
    output logic [7:0] o_data,
    output logic [7:0] o_used,
    output logic       o_flag
);
    assign o_data = 8'd3;
    assign o_used = 8'd1;
    assign o_flag = 1'b1;
endmodule
