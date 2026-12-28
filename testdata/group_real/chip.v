module CHIP #(
    parameter BUS_W = 32
) (
    input  clk_i,
    input  seed_i,
    output irq_o,
    output irq2_o
);

localparam SOC_AW = 12;

DIST #(.ADDR_W(SOC_AW), .DATA_W(BUS_W)) U_DIST (
    .clk_i(clk_i),
    .seed_i(seed_i)
);

TIMER #(.AW(SOC_AW), .DW(BUS_W)) U_TIMER (
    .clk_i(clk_i),
    .irq_o(irq_o)
);

DIST #(.ADDR_W(12), .DATA_W(BUS_W)) U_DIST2 (
    .clk_i(clk_i),
    .seed_i(seed_i)
);

PERIPH_WRAP #(.DATA_W(BUS_W)) U_WRAP (
    .clk_i(clk_i),
    .irq_o(irq2_o)
);

WB_M U_WBM (.clk(clk_i));
WB_S U_WBS (.clk(clk_i));

LANE #(8)  U_LANE0 (.clk(clk_i));
LANE #(16) U_LANE1 (.clk(clk_i));
PIPE       U_PIPE0 (.clk(clk_i));
PIPE #(16) U_PIPE1 (.clk(clk_i));
PIPE #(16) U_PIPE2 (.clk(clk_i));
BROKEN     U_BROKEN (.clk(clk_i));
VENDOR_PLL U_PLL (.clk(clk_i));

endmodule
