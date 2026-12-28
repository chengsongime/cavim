module LINK_TX import dma_pkg::*; import cfg::*; (link.src link, input logic clk);
  state_t state;
  logic [LANES-1:0] tag;
  bus_pkg::tag last_tag;
  bus_pkg::beat_t beat;
  function automatic logic [1:0] next(logic [1:0] a);
    return a ^ bus_pkg::next({2'b0, a})[1:0];
  endfunction
  always_ff @(posedge clk) state <= state == IDLE ? HALT : IDLE;
  assign tag = next(beat.tag[1:0]);
  assign beat = bus_pkg::beat_t'{tag: last_tag, last: tag[0]};
  assign last_tag = bus_pkg::tag'(bus_pkg::IDLE);
  assign link.valid = beat.last;
endmodule
