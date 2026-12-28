// No instance of this one: its width is 0 until somebody sets it.
module spare #(
    parameter WIDTH = 0
) (
    input  wire [7:0] a_i,
    output wire       b_o,
    output wire       c_o
);
    wire [7:0] w_a = a_i;

    assign b_o = w_a[WIDTH - 1];
    assign c_o = a_i[WIDTH - 1];
endmodule
