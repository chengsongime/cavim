module one (output logic o, p);
`ifdef FLX assign o = 1; `elsif ALT assign o = 2; `else assign o = 0; `endif
`ifdef FLX
  assign p = 1;
`endif
endmodule
