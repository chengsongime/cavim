module src (
  input  logic       clk_i,
`ifdef CNT
  output logic       m_any_o,
`endif
  output logic       m_valid_o,
  output logic [3:0] m_data_o,
  output logic       dbg_o
);
  assign m_valid_o = clk_i;
  assign m_data_o  = 4'd1;
  assign dbg_o     = clk_i;
`ifdef CNT
  assign m_any_o = clk_i;
`endif
endmodule

module dst (
  input logic       clk_i,
`ifdef CNT
  input logic       s_any_i,
`endif
  input logic       s_valid_i,
  input logic [3:0] s_data_i,
  input logic       dbg_i
);
endmodule
