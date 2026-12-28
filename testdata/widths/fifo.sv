module fifo #(
    parameter int W = 8,
    parameter int DEPTH = W * 2
) (
    input logic [W-1:0] i_data,
    output logic signed [W-1:0] o_data
);
    localparam int ADDR = $clog2(DEPTH);
    assign o_data = i_data;
endmodule
