module dst(
    input  logic       i_clk,
    input  logic [7:0] i_conn8,
    input  logic [7:0] i_tied8,
    input  logic [3:0] i_free4,
    input  logic [7:0] i_free8,
    output logic [7:0] o_q
);
    assign o_q = i_conn8 ^ i_tied8 ^ {4'd0, i_free4} ^ i_free8;
endmodule
