`include "def.vh"
module LANE (input logic clk, input logic d, output logic q);
    logic a;
    `BUFFER(a, d);
    `BUFFER(q, a);
endmodule
module TOP (input logic clk, input logic [1:0] d, output logic [1:0] q, output logic r);
    LANE U_L0 (.clk(clk), .d(d[0]), .q(q[0]));
    LANE U_L1 (.clk(clk), .d(d[1]), .q(q[1]));
    UNIT U_OWN (
        .clk_i (clk),
        .d_i   (d[0]),
        .q_o   (r)
    );
endmodule
