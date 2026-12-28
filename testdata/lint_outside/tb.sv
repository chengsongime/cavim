// The testbench: outside of [design].top.
module tb;
  logic a, y;
  top u_top(.a, .y);
  if (1) begin : g_check
    logic [3:0] w;
    assign w = nowhere;
  end
endmodule
