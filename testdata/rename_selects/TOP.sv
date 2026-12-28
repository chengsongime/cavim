module TOP (
    input  logic       d,
    output logic [8:0] q
);
    A U_A (.d(d), .i(d), .pin({8{d}}), .q(q[6:0]));
    B U_B (.d(d), .q(q[7]));
    C U_C (.k({8{d}}), .q(q[8]));
endmodule
