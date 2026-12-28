module TOP;
    logic       clk;
    logic [7:0] q;
    UNIT U_A (
        .clk_i (clk),
        .q_o   (q)      // data out
    );
    UNIT U_B (.clk_i(clk), .q_o());
endmodule
