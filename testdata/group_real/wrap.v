module PERIPH_WRAP #(
    parameter DATA_W = 32
) (
    input  clk_i,
    output irq_o
);

localparam ADDR_W = 12;

TIMER #(.AW(ADDR_W), .DW(DATA_W)) U_TIMER (
    .clk_i(clk_i),
    .irq_o(irq_o)
);

endmodule

// Not under CHIP, but it uses the same wrapper.
module OTHER_CHIP (input clk_i, output irq_o);
PERIPH_WRAP U_WRAP (.clk_i(clk_i), .irq_o(irq_o));
endmodule
