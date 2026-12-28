`define SPLIT
module split (b, a);
  output b;
  input a;
  `ifdef SPLIT
  input extra;
  `endif
  assign b = a;
endmodule
