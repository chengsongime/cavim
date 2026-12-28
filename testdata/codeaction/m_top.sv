module m_leaf(
    input  logic i_clk,
    output logic o_out
);
    assign o_out = i_clk;
endmodule

module m_top(
    input  logic i_clk,
    output logic o_out
);
    m_leaf u_leaf ();
endmodule
