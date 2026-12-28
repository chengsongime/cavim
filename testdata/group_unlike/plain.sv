`timescale 1ns/1ps
// No `ifdef can touch what these are made from.
`ifndef PLAIN_SV
`define PLAIN_SV
module plain_sizes #(parameter int CW = 4) (
  input logic clk_i
);
endmodule
module plain_net (
  input logic clk_i
);
  wire [3:0] bus;
  vsrc #(.W ($bits(bus))) u_src (
    .clk_i (clk_i)
  );
  vdst #(.W ($bits(bus))) u_dst (
    .clk_i (clk_i)
  );
endmodule
module plain_param (
  input logic clk_i
);
  plain_sizes #(.CW (4)) u_cfg (
    .clk_i (clk_i)
  );
  vsrc #(.W (u_cfg.CW)) u_src (
    .clk_i (clk_i)
  );
endmodule
module plain_fn (
  input logic clk_i
);
  function automatic int calc(int x);
    int y;
    y = x + 1;
    return y;
  endfunction
  vsrc #(.W (calc(3))) u_src (
    .clk_i (clk_i)
  );
  vdst #(.W (calc(3))) u_dst (
    .clk_i (clk_i)
  );
endmodule
`endif
