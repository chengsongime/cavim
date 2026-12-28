module uart(
    input  logic       i_clk,
    input  logic [3:0] i_thresh,
    output logic       o_tx
);
    assign o_tx = i_thresh > 4'd2;
endmodule
