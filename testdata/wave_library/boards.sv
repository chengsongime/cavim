module tb_chip;
  logic clk;
  chip    u_chip    (.clk(clk));
  monitor u_monitor (.clk(clk));
endmodule

module tb_unit;
  logic clk;
  monitor u_monitor (.clk(clk));
endmodule

// The cell of the vendor is not in the filelist.
module board (input logic pad);
  logic clk;
  vendor_pad u_pad  (.pad(pad), .c(clk));
  ring       u_ring (.clk(clk));
endmodule
