// see errcnt.sv
package cfg;
  localparam int unused = 1;
endpackage

module kid (
  input  logic clk_i
`ifdef DFT
  , input logic scan_en_i
`endif
`ifdef FPGA
  , input logic fclk_i
`elsif FAST
  , input logic tclk_i
`endif
  , output logic q_o
`ifdef DFT
  , output logic scan_o
`endif
);
  assign q_o = clk_i;
endmodule
