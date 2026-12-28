module RX import env_pkg::*; (
  input  logic clk,
  output logic [7:0] q,
  output logic full
);
  `include "state.svh"
  `include "ports.svh"
  logic [1:0] cnt;
  `include "count.svh"
  assign busy = flip(cnt[0]);
  assign q    = lane[0] ^ WIDTH'(busy);
  assign full = cnt == DEPTH - 1;
endmodule
