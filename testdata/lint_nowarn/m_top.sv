module m_top (
    input  logic [7:0] i_a, 
    output logic [3:0] o_y
);
    assign o_y = i_a;
    m_gone u_gone ();
    logic s_a; assign s_a = other_clk;
endmodule
