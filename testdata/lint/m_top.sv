module m_top(
    input  logic i_clk,
    input  logic address,
    output logic o_out
);
    logic data;
    assign o_out = i_clk;
    assign data = 1'b0;
endmodule
