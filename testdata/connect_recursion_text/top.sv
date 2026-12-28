module top (
    input logic       clk,
    input logic [7:0] bits
);
    logic [3:0] n;
    // This one keeps the top from being elaborated: the source text answers.
    if (NOT_DECLARED_EITHER) begin : g_none
    end

    popcount #(.N(8)) u_count (.i_bits(bits), .o_n(n));
    popcount #(.N(4)) u_low (.i_bits(bits[3:0]), .o_n());
    src u_src (.o_data());
    dst u_dst (.i_data());
endmodule
