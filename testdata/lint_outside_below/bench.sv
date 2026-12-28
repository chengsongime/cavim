// The testbench has no generate block of its own, what it instantiates has one.
`include "driver.svh"
module bench;
  logic a, y;
  top u_top(.a, .y);
  driver u_driver(.a);
endmodule
