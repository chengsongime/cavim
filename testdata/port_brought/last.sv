// The last item of a branch has no comma.
module k_last #(
  parameter A = 1,
`ifdef DFT
  parameter D = 4
`else
  parameter E = 4
`endif
) (
  input  logic clk_i,
  output logic q_o,
`ifdef DFT
  input  logic scan_i
`else
  input  logic func_i
`endif
);
endmodule
