`ifndef SECOND_SVH
`define SECOND_SVH
`ifdef DFT
`undef GUARDED
`define GUARDED input s, input t,
`endif
`endif
`ifdef DFT
`define BELOW input s, input t,
`endif
`ifdef DFT
`define TWO input s, input t,
`endif
`ifdef DFT
`define LAST input s, input t,
`endif
