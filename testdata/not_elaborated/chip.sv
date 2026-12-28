// The parameter of u_mid cannot be evaluated: chip is answered from its text.
module chip;
  if (1) begin : g
    mid u_mid ();
  end
endmodule
module mid;
  if (no_such_name) begin : a
    leaf u_leaf ();
  end
  leaf u_other ();
endmodule
