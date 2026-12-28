module top(
    input  logic i_b,
    output logic o_b
);
    leaf u_leaf (
        .i_d (i_b),
        .o_q (o_b)
    );
endmodule
