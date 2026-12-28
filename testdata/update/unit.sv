module UNIT #(parameter int W = 8)(
    input wire [W-1:0] in_data,
    input wire in_valid,
    output wire in_ready,
    input wire flush,
    output wire signed [W-1:0] in_result,
    output wire dbg
);
    assign in_ready = in_valid;
    assign in_result = in_data;
    assign dbg = flush;
endmodule
