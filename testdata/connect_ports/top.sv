module top(
    input  logic       i_clk,
    output logic [7:0] o_q
);
    logic [7:0] w_used;
    src u_src (
        .i_clk  (i_clk),
        .o_data (),
        .o_used (w_used)
    );
    dst u_dst (
        .i_clk   (i_clk),
        .i_conn8 (w_used),
        .i_tied8 (8'd0),
        .i_free4 (),
        .o_q     (o_q)
    );
endmodule
