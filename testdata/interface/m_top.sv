module m_src(
    input  logic i_clk,
    output logic o_data
);
    assign o_data = i_clk;
endmodule

module m_dst(
    input  logic i_clk,
    input  logic i_data,
    output logic o_q
);
    assign o_q = i_data;
endmodule

module m_top(
    input  logic i_clk,
    output logic o_q
);
    logic s_data;
    m_src u_src (
        .i_clk  (i_clk),
        .o_data (s_data)
    );
    m_dst u_dst (
        .i_clk  (i_clk),
        .i_data (s_data),
        .o_q    (o_q)
    );
endmodule
