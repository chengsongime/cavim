package sim_pkg;
  typedef logic S;
endpackage

module src (
  input  logic       clk_i,
  output logic       m_valid_o,
  output logic [3:0] m_data_o,
  output logic       dbg_o
);
  assign m_valid_o = clk_i;
  assign m_data_o  = 4'd1;
  assign dbg_o     = clk_i;
endmodule

module src_fpga (
  input  logic       clk_i,
  output logic       m_valid_o,
  output logic [3:0] m_data_o
);
  assign m_valid_o = clk_i;
  assign m_data_o  = 4'd2;
endmodule

module dst (
  input logic       clk_i,
  input logic       s_valid_i,
  input logic [3:0] s_data_i,
  input logic       dbg_i
);
endmodule

// A port in each branch of an `elsif chain.
module psrc (
  input  logic clk_i,
`ifdef A
  output logic m_x_o,
`elsif B
  output logic m_y_o,
`else
  output logic m_z_o,
`endif
  output logic m_valid_o
);
endmodule

module pdst (
  input logic clk_i,
`ifdef A
  input logic s_x_i,
`elsif B
  input logic s_y_i,
`else
  input logic s_z_i,
`endif
  input logic s_valid_i
);
endmodule

module vsrc #(parameter int W = 8) (
  input  logic         clk_i,
  output logic [W-1:0] m_data_o,
  output logic         m_valid_o
);
  assign m_data_o  = '0;
  assign m_valid_o = clk_i;
endmodule

module vdst #(parameter int W = 8) (
  input logic         clk_i,
  input logic [W-1:0] s_data_i,
  input logic         s_valid_i
);
endmodule
