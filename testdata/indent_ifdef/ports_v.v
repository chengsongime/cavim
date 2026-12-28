module ports #(
  parameter W = 8
) (
  input  logic         clk,
  input  logic         rst_n,
`ifdef HAS_DBG
  output logic [W-1:0] dbg,
`elsif HAS_TRACE
  output logic         trace,
`endif
  input  logic [W-1:0] din,
  output logic [W-1:0] dout
);
`ifndef SYNTHESIS
  initial $display("sim");
`endif
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) dout <= '0;
`ifdef FAST
    else dout <= din;
`else
    else dout <= ~din;
`endif
  end
endmodule
