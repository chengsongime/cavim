module SRC (
    input wire a_core_clk,
    input wire dla_clk_ovr_on_sync,
    input wire global_clk_ovr_on_sync,
    input wire clock_enable_i,
    output wire out_data
);
    assign out_data = 1'b0;
endmodule

module DST (input wire clk_core, input wire clk_sel, input wire in_data);
endmodule

module TWO (input wire rd_core_clk, input wire wr_core_clk, input wire in_data);
endmodule

module TOP (input wire core, input wire bus, input wire ctl);
    SRC U_SRC (
        .a_core_clk (core),
        .dla_clk_ovr_on_sync (ctl),
        .global_clk_ovr_on_sync (ctl),
        .clock_enable_i (ctl)
    );
    DST U_DST (.clk_core (bus), .clk_sel (ctl));
    TWO U_TWO (.rd_core_clk (core), .wr_core_clk (bus));
endmodule
