module top #(
    parameter N = 1
) (
    input  [7:0] i_d,
    output [7:0] o_q
);
    wire [`WIDTH-1:0] w_half;

    leaf u_leaf (
        .i_a(i_d),
        .o_y(w_half),
        .nosuch(1'b0)
    );
    gone u_gone (.i_a(w_half));
    assign o_q = {w_half, w_half};
endmodule
