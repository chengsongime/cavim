module src (
    output logic o_data
);
    assign o_data = 1'b1;
endmodule

module dst (
    input logic i_data
);
endmodule

module last_bit (
    input  logic i_bit,
    output logic o_bit
);
    assign o_bit = i_bit;
endmodule

// Legal: the recursion ends at one bit.
module popcount #(
    parameter N = 8
) (
    input  logic [N-1:0] i_bits,
    output logic [3:0]   o_n
);
    if (N > 1) begin : g_split
        logic [3:0] a, b;
        popcount #(.N(N / 2)) u_a (.i_bits(i_bits[N/2-1:0]), .o_n(a));
        popcount #(.N(N / 2)) u_b (.i_bits(i_bits[N-1:N/2]), .o_n(b));
        assign o_n = a + b;
    end
    else begin : g_bit
        assign o_n[3:1] = '0;
        last_bit u_last (.i_bit(i_bits[0]), .o_bit(o_n[0]));
    end
endmodule
