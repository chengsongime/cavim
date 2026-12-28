// Project-wide macros: compiled first, never `include'd by the files that use them.
`define REG_W 4
`define FLOP(q, d) always_ff @(posedge clk) q <= d;
`define LEAF(name) leaf name ();
