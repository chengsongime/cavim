module FIFO #(
    parameter W_DATA = 8
) (
    input  logic              i_clk,
    input  logic              i_rst_n,
    input  logic [W_DATA-1:0] i_data,
    output logic [W_DATA-1:0] o_data
);
endmodule
