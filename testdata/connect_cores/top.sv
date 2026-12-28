module top (input logic clk);
    for (genvar i = 0; i < 2; ++i) begin : g_cores
        core u_core (.clk (clk));
    end
    stat u_stat (.clk (clk));
endmodule
