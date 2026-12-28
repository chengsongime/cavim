// The text for all and the one under an `ifdef stand in different files; the order of the
// `include lines says which one counts.
`define BELOW input z,
`define GUARDED input z,
`define THERE input z,
`include "first.svh"
`include "second.svh"
`ifdef DFT
`include "there.svh"
`include "one.svh"
`else
`include "other.svh"
`endif
// The text for all comes from first.svh.
`ifdef DFT
`undef TAKEN
`define TAKEN
`endif
// The last one is for all.
`undef LAST
`define LAST input z,
// Read again, and there is nothing more behind its `ifndef.
`include "first.svh"

module k_below (
  input a,
  `BELOW
  output b
);
endmodule

module k_guarded (
  input a,
  `GUARDED
  output b
);
endmodule

module k_there (
  input a,
  `THERE
  output b
);
endmodule

module k_two (
  input a,
  `TWO
  output b
);
endmodule

module k_nested (
  input a,
  `NESTED
  output b
);
endmodule

module k_branch (
  input a,
  `BRANCH
  output b
);
endmodule

module k_taken (
  input a,
  `TAKEN
  output b
);
endmodule

module k_last (
  input a,
  `LAST
  output b
);
endmodule
