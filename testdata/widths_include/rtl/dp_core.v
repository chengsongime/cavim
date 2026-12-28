`include "defines.vh"
module dp_core (
    clk,
    din,
    dout
);
input                clk;
input  [`DATA_W-1:0] din;
output [`DATA_W-1:0] dout;
reg    [`DATA_W-1:0] stage_q;

always @(posedge clk) stage_q <= din;
assign dout = stage_q;
endmodule
