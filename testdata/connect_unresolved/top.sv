module top(
    input  logic i_clk
);
    wrap u_wrap (.i_clk(i_clk));
    src  u_src  (.o_data());
    dst  u_dst  (.i_data());
endmodule
