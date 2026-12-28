// 中间层
module mid (
    input  logic       clk,
    input  logic       rst_n,
    input  logic [7:0] i_d,
    output logic [7:0] o_q
);
    /* 数据通路 */ leaf u_leaf (
        .clk   (clk),
        /* 复位 */ .rst_n (rst_n),
        .i_d   (i_d),
        .o_q   (o_q),
        .o_busy()
    );
endmodule
