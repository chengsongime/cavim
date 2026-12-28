module CHIP (input wire clk, output wire [3:0] b); // the top
  MID U_MID (.clk(clk), .a(4'h3), .b(b));
  SINK U_SINK (.clk(clk));
  LEAFY U_LEAFY ();
  WRAP U_WRAP (.clk(clk));
  SIZED U_SIZED (.clk(clk));
  WIDE #(.QQ(3)) U_WIDE (.clk(clk));
  OFF U_OFF (.clk(clk));
  REGION U_REGION (.clk(clk));
`ifndef __ICARUS__
  HAS_IF U_HAS_IF (.clk(clk));
`endif
endmodule

module SIZED (input wire clk);
`include "sizes.vh" // widths
  GEN #(.W(CW)) U_GEN (.clk(clk));
  SINK #(.W(CW)) U_SINK (.clk(clk));
endmodule

module WIDE #(parameter QQ = 3) (input wire clk);
  GEN #(.Q(QQ)) U_GEN (.clk(clk));
  SINK #(.Q(QQ)) U_SINK (.clk(clk));
endmodule

module OFF (input wire clk); // three configurations
`ifdef NARROW
  localparam OW = 2; // narrow
`else
  localparam OW = 6; // wide
`endif // OW
  GEN #(.W(OW)) U_GEN ( // generator
`ifdef DBG
    .out_valid(),
`endif
    .clk(clk)
  );
  SINK #(.W(OW)) U_SINK ( // sink
`ifdef FPGA
    .clk(clk)
`endif
  );
  SINK #(.W(OW)) U_PLAIN ( // plain
    .clk(clk)
  );
endmodule

module REGION (input wire clk);
  GEN U_PRE (.clk(clk));
`ifndef STUB
  localparam RW = 12;
  GEN #(.W(RW)) U_GEN (
`ifdef DBG
    .clk(U_PRE.out_valid),
`endif
    .pix_num()
  );
  SINK #(.W(RW)) U_SINK (.clk(clk));
`else
  localparam RW = 2;
`endif
  SINK #(.W(RW)) U_FAR (.clk(clk));
endmodule
