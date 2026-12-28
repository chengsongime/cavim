// The ports are listed by name and declared below.
module old (clk_i,
`ifdef ERRCNT
  err_o,
`endif
  q_o);
  input clk_i;
`ifdef ERRCNT
  output err_o;
`endif
  output q_o;
  assign q_o = clk_i;
endmodule
