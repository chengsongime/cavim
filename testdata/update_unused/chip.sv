module chip;
    logic clk;
    localparam bit ON = 0;
    if (ON) begin : g_on
        leaf_off u_off (
            .clk (clk),
            .q   ()
        );
        leaf_mix u_mix_off (
            .clk (clk),
            .q   ()
        );
    end
    leaf_mix u_mix (
        .clk (clk),
        .q   ()
    );
    leaf_param #(4, 2) u_param (
        .clk (clk),
        .q   ()
    );
    leaf_done u_done (
        .clk (clk),
        .q   ()
    );
`ifdef FPGA
    leaf_mix u_mix_fpga (
        .clk (clk),
        .q   ()
    );
`endif
endmodule
