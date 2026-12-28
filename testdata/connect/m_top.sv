module m_top(
    input  logic i_clk,
    input  logic i_data,
    output logic o_data
);
    logic s_mid_a;
    logic s_mid_b;
    m_mid u_mid_a (
        .i_clk  (i_clk),
        .i_data (i_data),
        .o_data (s_mid_a)
    );
    m_mid u_mid_b (
        .i_clk  (i_clk),
        .i_data (s_mid_b),
        .o_data (o_data)
    );
endmodule
