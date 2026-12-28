module CEL (input wire d, output wire q, output wire qn);
  assign q = d;
  assign qn = ~d;
endmodule
