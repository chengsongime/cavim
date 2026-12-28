`define WITH_TRACE 1
`define TRACE(msg) $display(msg)
module top (
  input logic clk
);
  localparam int W = 4;

  always @(posedge clk) begin
    x <= 1;
  end
endmodule
