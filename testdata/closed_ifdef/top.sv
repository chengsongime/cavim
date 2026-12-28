module TOP (input wire clk);
    MID U_MID (.clk (clk));
    SINK U_SINK (.clk (clk));
endmodule
