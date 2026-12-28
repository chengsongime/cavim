module CUT #(
    parameter type T = logic
) (
    input  T d_i,
    output T d_o
);
assign d_o = d_i;
endmodule
