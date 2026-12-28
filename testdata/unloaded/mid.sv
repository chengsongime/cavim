module mid (
    input  logic       clk,
    input  logic [7:0] m_din,
    output logic [7:0] m_dout
);
    logic [7:0] s1;
    leaf U_A (.clk(clk), .din(m_din), .dout(s1));
    leaf U_B (.clk(clk), .din(s1), .dout(m_dout));
endmodule
