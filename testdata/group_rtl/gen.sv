`include "defs.vh"
module GEN #(parameter W = 4, parameter Q = 4) (
    input wire clk,
    output wire [W-1:0] out_data,
    output wire [`PIX_W-1:0] pix_mac,
    output wire [pk::KW-1:0] pix_pkg,
    output wire [pk::twice(Q)-1:0] pix_fun,
    output wire [6:0] pix_num,
    output wire out_valid
);
  assign out_data = 0;
  assign pix_mac = 0;
  assign pix_pkg = 0;
  assign pix_fun = 0;
  assign pix_num = 0;
  assign out_valid = clk;
endmodule
