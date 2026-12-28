module m_top (
    input  logic i_clk,
    output logic o_out
);
    m_leaf u_leaf (
        .i_clk (i_clk),
        .o_out (o_out)
    );
endmodule
