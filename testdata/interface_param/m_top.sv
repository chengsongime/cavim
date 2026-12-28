module m_src #(
    parameter int W = 8
)(
    input  logic         i_clk,
    output logic [W-1:0] o_data
);
    assign o_data = '0;
endmodule

module m_dst #(
    parameter int W_DIV = 4,
    parameter int DEPTH = 2
)(
    input  logic       i_clk,
    input  logic [7:0] i_data,
    output logic       o_q
);
    assign o_q = i_data[0];
endmodule

module m_top(
    input  logic i_clk,
    output logic o_q
);
    logic [7:0] s_data;
    m_src #(.W(8)) u_src (
        .i_clk  (i_clk),
        .o_data (s_data)
    );
    m_dst #(.W_DIV(16)) u_dst (
        .i_clk  (i_clk),
        .i_data (s_data),
        .o_q    (o_q)
    );
endmodule
