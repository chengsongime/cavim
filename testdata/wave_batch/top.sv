module TOP(input wire clk);
    LEAF U_A(.wr_valid(clk), .wr_data(8'h55), .wr_ready());
    LEAF U_B(.wr_valid(clk), .wr_data(8'haa), .wr_ready());
    wire mix = U_A.fire ^ U_B.fire ^ U_A.fire;
endmodule
