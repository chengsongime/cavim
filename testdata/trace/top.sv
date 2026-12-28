module top (
    input logic clk, en, choose,
    input logic [7:0] left, right, other,
    output logic [3:0] q,
    output logic [3:0] mirror
);
    logic [7:0] w_result, unused_result;
    logic [3:0] high, low, stage;
    lane u0 (.a(left), .b(right), .sel(choose), .result(w_result));
    lane u1 (.a(other), .b(right), .sel(choose), .result(unused_result));
    assign {high, low} = w_result;
    assign mirror = low;
    always_ff @(posedge clk)
        if (en) stage <= high;
    assign q = stage;
    wire loop_a, loop_b;
    assign loop_a = loop_b;
    assign loop_b = loop_a;
    wire [7:0] sum = left + right;
    wire [2:0] idx = other[2:0];
    logic [7:0] dynamic_bus;
    always_comb dynamic_bus[idx] = en;
    wire [3:0] part = other[2 +: 4];
endmodule
