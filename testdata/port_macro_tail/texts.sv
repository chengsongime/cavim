// A text of the macro for all, and another one under an `ifdef.
`define FIRST input z,
`ifdef DFT
`define FIRST input s, input t,
`endif
module k_first (
  input a,
  `FIRST
  output b
);
endmodule

`define UNDEF input z,
`ifdef DFT
`undef UNDEF
`define UNDEF input s, input t,
`endif
module k_undef (
  input a,
  `UNDEF
  output b
);
endmodule

// The text for all stands behind, for all that has none by then.
`ifdef DFT
`define LATER input s, input t,
`endif
`ifndef LATER
`define LATER input z,
`endif
module k_later (
  input a,
  `LATER
  output b
);
endmodule

// None at all under the condition.
`define AWAY input z,
`ifdef DFT
`undef AWAY
`define AWAY
`endif
module k_away (
  input a,
  `AWAY
  output b
);
endmodule

// The last one is for all.
`ifdef DFT
`define LAST input s, input t,
`endif
`define LAST input z,
module k_last (
  input a,
  `LAST
  output b
);
endmodule

// Three of them.
`define THREE input z,
`ifdef DFT
`define THREE input s, input z,
`endif
`ifdef BIST
`define THREE input t,
`endif
module k_three (
  input a,
  `THREE
  output b
);
endmodule

// The text for all stands here, the other one in an `include file.
`include "defs.svh"
`ifndef SHARED
`define SHARED input z,
`endif
module k_shared (
  input a,
  `SHARED
  output b
);
endmodule

// What is asked for is the macro itself.
`define AGAIN input z,
`ifdef DFT
`undef AGAIN
`endif
`ifdef AGAIN
`define AGAIN input s,
`else
`define AGAIN input t,
`endif
module k_again (
  input a,
  `AGAIN
  output b
);
endmodule
