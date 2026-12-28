module m_top (
    input  logic        i_clk,
    input  logic        i_rst_n,
    input  logic [15:0] i_data,
    input  logic        i_unused,
    output logic [7:0]  o_data,
    output logic        o_flag
);
    logic [7:0] r_q;
    always_ff @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) r_q <= '0;
        else          r_q <= i_data;
    end
    assign o_data = r_q;
    m_leaf u_leaf (.i_a(r_q[0]), .o_b());
endmodule
