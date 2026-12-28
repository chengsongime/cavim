module m_src(
    input  logic       i_clk,
    output logic [3:0] o_a
);
    assign o_a = 4'd5;
endmodule

module m_dst(
    input  logic       i_clk,
    input  logic [3:0] i_a,
    output logic       o_q
);
    assign o_q = |i_a;
endmodule

module m_top(
    input  logic       i_clk,
    output logic       o_q,
    output logic [3:0] o_x
);
    logic [3:0] s_a;
    m_src u_src (
        .i_clk (i_clk),
        .o_a   (s_a)
    );
    m_dst u_dst (
        .i_clk (i_clk),
        .i_a   (4'd0),
        .o_q   (o_q)
    );
    assign o_x = s_a;
endmodule
