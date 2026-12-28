module m_sub(
    input  logic i_clk,
    output logic data,
    output logic o_out
);
    assign data = i_clk;
    assign o_out = i_clk;
endmodule
