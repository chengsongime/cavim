module uart_tx(
    input  logic i_clk,
    output logic o_tx
);
    uart_leaf u_l (.i_clk(i_clk));
    assign o_tx = i_clk;
endmodule
