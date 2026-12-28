module top(
    input  logic i_a,
    output logic o_a
);
    leaf u_leaf (
        .i_d (i_a),
        .o_q (o_a)
    );
endmodule
