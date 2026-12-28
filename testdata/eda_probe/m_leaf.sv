module m_leaf (
    input  logic i_a,
    output logic o_b
);
    assign o_b = i_a & undeclared_sig;
endmodule
