module m_nobegin (
    input  logic i_clk,
    input  logic i_rst_n,
    input  logic i_d
);
logic w_d, r_d;

assign w_d = i_d;

always_ff @(posedge i_clk or negedge i_rst_n)
    if (!i_rst_n) r_d <= '0;
    else          r_d <= w_d;
endmodule
