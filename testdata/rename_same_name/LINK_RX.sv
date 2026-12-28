module LINK_RX import bus_pkg::*; (link link, input logic clk, output logic [3:0] y);
  state_t state;
  int i;
  always_ff @(posedge clk) state <= state == IDLE ? BUSY : IDLE;
  for (genvar i = 0; i < 2; i++) begin : g
    assign y[i] = link.valid;
  end
  initial begin
    i = 0;
    for (int i = 0; i < 4; i++) $display(i, next(4'(i)));
  end
  assign y[3:2] = 2'(i);
endmodule
