module core (
    input logic clk
);
    wrap u_wrap (.clk (clk));
    dst u_dst (.clk (clk));
    if (1) begin : g_more
        dst u_more (.clk (clk));
    end
endmodule
