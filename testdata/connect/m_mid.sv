module m_mid(
    input  logic i_clk,
    input  logic i_data,
    output logic o_data
);
    m_leaf u_leaf (
        .i_clk  (i_clk),
        .i_data (i_data),
        .o_data (o_data)
    );
endmodule
