module m_fifo(
    input  logic i_data,
    output logic o_data,
    output logic o_valid
);
    assign o_data  = i_data;
    assign o_valid = i_data;
endmodule

module m_top(
    input  logic i_clk,
    output logic o_out
);
    m_fifo u_fifo (
        .i_data  (s_data),
        .o_data  (s_data_o),
        .o_valid (s_valid)
    );
    assign o_out = s_data_o;
endmodule
