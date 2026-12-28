`ifndef PORTS_SVH
`define PORTS_SVH
`ifdef DFT
`define SCAN_PORTS \
  input logic scan_i,
`else
`define SCAN_PORTS
`endif
`define BUS_PORTS(p, W = 8) \
  input  logic [W-1:0] p``_data_i, \
  output logic         p``_ready_o,
`define INV(x) x = -1
`endif
