// The macro behind a default value only calls the one that brings something.
`ifdef B
`define MORE_P , parameter int D = 1 , parameter E = 3
`define MORE_I , input t_i , input logic u_i
`define VALUE_P 1, parameter int D = 1, parameter E = 3
`define ONE_D , parameter D = 1
`define ONE_E , parameter E = 1
`define BOTH `ONE_D `ONE_E
`else
`define MORE_P
`define MORE_I
`define VALUE_P 1
`define BOTH
`endif
`define CALL_P `MORE_P
`define CALL_CALL_P `CALL_P
`define CALL_I `MORE_I
`define W 8
`define CALL_W `W
`define TWICE * `CALL_W

module k_call #(
  parameter int P = 1
  `CALL_CALL_P
) (
  input a
);
endmodule

module k_both #(parameter int P = `W `BOTH) (input a);
endmodule

module k_based #(
  parameter [7:0] P = 8'hFF `CALL_P
) (
  input a
);
endmodule

module k_inside #(
  parameter int P = `VALUE_P
) (
  input a
);
endmodule

module k_unknown #(
  parameter int P = 1
  `NOWHERE
) (
  input a
);
endmodule

module k_port (
  input a = 1'b0
  `CALL_I
);
endmodule

// The macros are a part of the value.
module k_value #(
  parameter P = 1 `TWICE,
  parameter F = 8'h`BY_HAND,
  parameter G = {`W, `CALL_W}
) (
  input a
);
endmodule
