module TX import env_pkg::*; (
  input  logic clk,
  output logic [7:0] q
);
  `include "state.svh"
  `include "ports.svh"
  logic [2:0] cnt;
  `include "count.svh"
  assign busy = cnt[1];
  word_t last;
  assign last = lane[1] + WIDTH;
  assign q = flip(busy) ? last : '0;
endmodule
