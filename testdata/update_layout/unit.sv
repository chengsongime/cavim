module UNIT (
    input  logic       clk_i,
    input  logic       flush_i,
    output logic [7:0] q_o,
    output logic       busy_o
);
    assign q_o = 8'd0;
    assign busy_o = flush_i;
endmodule
