module UNIT (
    input  logic clk_i,
    input  logic d_i,
    input  logic en_i,
    output logic q_o
);
    always_ff @(posedge clk_i) if (en_i) q_o <= d_i;
endmodule
