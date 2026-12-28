module top (
    input  logic d_i,
    output logic q_o
);
    cell_a u_a (.d_i(d_i), .q_o(q_o));
endmodule
