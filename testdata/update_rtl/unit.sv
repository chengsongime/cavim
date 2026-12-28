module UNIT #(parameter W = 4) (
    input wire clk,
    input wire go,
    input wire flush,
    input wire [W-1:0] din,
    output wire [W-1:0] dout,
    output wire [`TAG_W-1:0] tag,
    output wire full
);
  assign dout = din & {W{go & ~flush & clk}};
  assign tag = 0;
  assign full = go;
endmodule
