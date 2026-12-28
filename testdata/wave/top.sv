module TOP(input wire clk);
    LEAF U_A(.clk(clk), .data(8'h35));
    LEAF U_B(.clk(clk), .data(8'h62));
    for (genvar n = 1; n <= 2; n++) begin : lanes
        LEAF U_LEAF(.clk(clk), .data(n[7:0]));
    end
endmodule
