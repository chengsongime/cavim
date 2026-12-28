// iverilog has no interface ports.
`ifndef __ICARUS__
interface ctl_if;
  logic run;
  modport slv(input run);
endinterface

module GATED (input wire clk, ctl_if.slv ctl, output wire [3:0] out_data);
  assign out_data = {4{ctl.run & clk}};
endmodule

module HAS_IF (input wire clk);
  ctl_if i_ctl();
  assign i_ctl.run = clk;
  GATED U_GATED (.clk(clk), .ctl(i_ctl));
  SINK U_SINK (.clk(clk));
endmodule
`endif
