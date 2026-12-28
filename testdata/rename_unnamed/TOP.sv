module TOP
    import cfg_pkg::*;
(
    input  logic       clk,
    input  logic       d,
    output logic [3:0] q
);
    assign q[3] = CFG.on & CFG.depth[0];
    QUEUE U_Q (.clk(clk), .d(d), .q(q[2:0]));
endmodule
