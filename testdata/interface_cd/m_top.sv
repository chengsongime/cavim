module m_src(
    input  logic       i_clk,
    output logic [3:0] o_a,
    output logic [7:0] o_b
);
    assign o_a = '0;
    assign o_b = '0;
endmodule

module m_dst(
    input  logic       i_clk,
    input  logic [3:0] i_a,
    input  logic [7:0] i_b,
    output logic       o_q
);
    assign o_q = |{i_a, i_b};
endmodule

module m_top(
    input  logic i_clk,
    output logic o_q
);
    logic [3:0] s_a;
    m_src u_src (
        .i_clk (i_clk),
        .o_a   (s_a),
        .o_b   ()
    );
    m_dst u_dst (
        .i_clk (i_clk),
        .i_a   (s_a),
        .i_b   (),
        .o_q   (o_q)
    );
endmodule
