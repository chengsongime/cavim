// The macro in the body brings whole declarations.
`ifdef B
`define SEMI ; parameter D = 1; parameter E = 3
`define DECLS parameter D = 1; parameter E = 3;
`define PARAM(n, v) parameter n = v;
`define IF_B(x) x
`else
`define SEMI
`define DECLS
`define PARAM(n, v)
`define IF_B(x)
`endif
`define CALL `DECLS
`define ALWAYS parameter D = 1; parameter E = 3;
`define WIDTH 4
`define ASSERT(x) assert property (@(posedge a) x);
`define FF(q, d) always_ff @(posedge a) q <= d;

module k_semi (input a);
  parameter P = 1 `SEMI;
endmodule

module k_decls (input a);
  parameter P = 1;
  `DECLS
endmodule

module k_param (input a);
  parameter P = 1;
  `PARAM(D, (1 + 2))
  `PARAM(E,
    3)
endmodule

module k_if_b (input a);
  parameter P = 1;
  `IF_B(parameter D = 1;)
  `IF_B(
    parameter F = (1 + 2);
    parameter E = 3;
  )
endmodule

module k_wrap (input a);
  parameter P = 1;
  `CALL
endmodule

module k_global (input a);
  parameter P = 1;
  `GLOBAL
endmodule

module k_use (input a);
  parameter P = 1;
`ifdef B
  `ALWAYS
`endif
endmodule

module k_file (input a);
  parameter P = 1;
  `include "decls.svh"
endmodule

module k_deep (input a);
  parameter P = 1;
  `include "decls_out.svh"
endmodule

// These bring no parameter.
module k_plain (input a);
  parameter P = `WIDTH;
  logic [`WIDTH-1:0] q;
  `FF(q, 1)
  `ASSERT(q == 1)
  `NOBODY_KNOWS(q)
endmodule
