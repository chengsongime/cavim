module MID (
    input wire clk
);
`ifdef FAST
    wire speed = 1'b1;
`else
    wire speed = 1'b0;
`endif
    LEAF U_LEAF (.clk (clk & speed));
endmodule
