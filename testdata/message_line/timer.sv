module timer (
    input  logic clk_i,
    output logic expired_o,
    output logic tick_o
);
    assign expired_o = clk_i;
`ifdef MSG_FAST
    assign tick_o = 1'b1;
`else
    assign tick_o = clk_i;
`endif
endmodule
