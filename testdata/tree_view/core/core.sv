module core(
    input  logic i_clk
);
    core_leaf u_a (.i_clk(i_clk));
    core_leaf u_b (.i_clk(i_clk));
endmodule
