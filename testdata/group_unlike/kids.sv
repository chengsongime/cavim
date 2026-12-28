`timescale 1ns/1ps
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

module dst (
  input logic       clk_i,
  input logic       s_valid_i,
  input logic [3:0] s_data_i,
  input logic       dbg_i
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

// Without a port that src has.
module src_bb (
  input  logic       clk_i,
  output logic [3:0] m_data_o
);
  assign m_data_o = 4'd3;
endmodule
