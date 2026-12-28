module m_top(
    input  logic i_clk,
    input  logic address,
    output logic o_out
);
    m_sub u_sub (.i_clk(i_clk), .data(), .o_out(o_out));
endmodule
