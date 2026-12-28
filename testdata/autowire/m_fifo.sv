module m_fifo(
    input  logic i_data,
    output logic o_data,
    output logic o_valid
);
    assign o_data  = i_data;
    assign o_valid = i_data;
endmodule
