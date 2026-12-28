module m_count #(
    parameter  int unsigned Width = 2,
    localparam int unsigned CntWidth = $clog2(Width)
)(
    input  logic                i_rst,
    output logic [CntWidth-1:0] o_cnt
);
    assign o_cnt = '0;
endmodule

module m_top(
    input logic i_rst
);
    m_count #(.Width(8)) u_a (
        .i_rst (i_rst),
        .o_cnt ()
    );
    m_count #(.Width(8)) u_b (
        .i_rst (i_rst),
        .o_cnt ()
    );
endmodule
