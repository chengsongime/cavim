`include "defs.vh"
module SINK #(parameter W = 4, parameter Q = 4) (
    input wire clk,
    input wire [W-1:0] in_data,
    input wire [`PIX_W-1:0] spix_mac,
    input wire [pk::KW-1:0] spix_pkg,
    input wire [pk::twice(Q)-1:0] spix_fun,
    input wire [6:0] spix_num,
    input wire in_valid
);
endmodule
