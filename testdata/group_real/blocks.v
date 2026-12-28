`timescale 1ns/1ps
// Shapes from real designs: _i/_o on every port, i_/o_ in front of the group,
// parameterised widths, a constant tie-off.
module DIST #(parameter ADDR_W = 12, parameter DATA_W = 32) (
    input                     clk_i,
    output                    outport0_awvalid_o,
    input                     outport0_awready_i,
    output [ADDR_W-1:0]       outport0_awaddr_o,
    output                    outport0_wvalid_o,
    input                     outport0_wready_i,
    output [DATA_W-1:0]       outport0_wdata_o,
    output [(DATA_W/8)-1:0]   outport0_wstrb_o,
    input                     seed_i
);
assign outport0_awvalid_o = seed_i;
assign outport0_wvalid_o  = outport0_awready_i;
assign outport0_awaddr_o  = {ADDR_W{seed_i}};
assign outport0_wdata_o   = {DATA_W{outport0_wready_i}};
assign outport0_wstrb_o   = {(DATA_W/8){1'b1}};
endmodule

module TIMER #(parameter AW = 12, parameter DW = 32) (
    input                 clk_i,
    input                 cfg_awvalid_i,
    output                cfg_awready_o,
    input  [AW-1:0]       cfg_awaddr_i,
    input                 cfg_wvalid_i,
    output                cfg_wready_o,
    input  [DW-1:0]       cfg_wdata_i,
    input  [DW/8-1:0]     cfg_wstrb_i,
    output                irq_o
);
assign cfg_awready_o = cfg_awvalid_i;
assign cfg_wready_o  = cfg_wvalid_i;
assign irq_o         = &cfg_wdata_i & &cfg_awaddr_i & &cfg_wstrb_i;
endmodule

module WB_M (input clk, output o_wb_cyc, output [7:0] o_wb_adr, input i_wb_ack);
assign o_wb_cyc = 1'b1;
assign o_wb_adr = {8{i_wb_ack}};
endmodule

module WB_S (input clk, input i_wb_cyc, input [7:0] i_wb_adr, output o_wb_ack);
assign o_wb_ack = i_wb_cyc;
endmodule

// A command handshake: not AXI-Stream in spite of the name.
module CMD_M (input clk, output m_axis_desc_valid, input m_axis_desc_ready, output [3:0] m_axis_desc_len);
assign m_axis_desc_valid = 1'b1;
assign m_axis_desc_len = 4'd3;
endmodule

module CMD_S (input clk, input s_axis_desc_valid, output s_axis_desc_ready, input [3:0] s_axis_desc_len,
              input [1:0] s_axis_desc_tag);
assign s_axis_desc_ready = s_axis_desc_valid;
endmodule
