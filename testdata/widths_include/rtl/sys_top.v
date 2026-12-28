`include "defines.vh"
module sys_top (
    clk,
    din,
    dout
);
input                clk;
input  [`DATA_W-1:0] din;
output [`DATA_W-1:0] dout;

dp_core u_dp_core (
    .clk  (clk),
    .din  (din),
    .dout (dout)
);
endmodule
