module TOP (
    input  logic clk,
`ifdef LOCKSTEP
    input  chip_pkg::flag_t shadow,
`endif
    output logic done
);
    logic busy, hold;
    assign busy = clk;
    assign hold = 1'b0;
    LEAF U_LEAF (.*);
`ifdef LOCKSTEP
    logic done2;
    LEAF U_SHADOW (.done(done2), .*);
`endif
endmodule
