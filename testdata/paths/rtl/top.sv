module top (
    input  logic       clk,
    input  logic       rst_n,
    input  logic [7:0] i_d,
    output logic [7:0] o_q,
    output logic [7:0] o_r,
    output logic [3:0] o_low
);
    // 主通路
    mid u_mid (
        .clk  (clk),
        .rst_n(rst_n),
        .i_d  (i_d),
        .o_q  (o_q)
    );
    leaf u_leaf (
`include "ports.svh"
        .i_d(i_d), .o_q(o_r), .o_busy()
    );
    sink u_sink (
        .clk   (clk),
        .i_hold(1'b0)  // 未用
    );
    /* 低位 */ assign o_low = i_d;
endmodule
