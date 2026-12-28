module FIFO #(
    parameter int WIDTH = 8,
    parameter int TAG = 0
)(
    input logic [WIDTH-1:0] wr_data,
    input logic wr_valid,
    output logic wr_ready,
    output logic dbg
);
endmodule
