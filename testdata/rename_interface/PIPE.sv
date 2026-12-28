module PIPE #(parameter W = 1) (
    input  logic         clk,
    input  logic [W-1:0] d_in,
    output logic [W-1:0] d_out
);
    always_ff @(posedge clk) d_out <= d_in;
endmodule
