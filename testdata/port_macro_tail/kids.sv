// The macro that brings a port or a parameter stands right behind a default value.
`ifdef B
`define MORE_P , parameter int D = 1 , parameter E = 3
`define MORE_I , input t_i , input logic u_i
`else
`define MORE_P
`define MORE_I
`endif
`define W 8
`define TWICE * 2
`define MAX(a, b) ((a) > (b) ? (a) : (b))

module k_param #(
  parameter int P = 1
  `MORE_P
) (
  input a
);
endmodule

module k_string #(parameter P = "a, b" `MORE_P) (input a);
endmodule

module k_group #(parameter P = (1 + 2) /* sum */ `MORE_P) (input a);
endmodule

module k_word #(parameter P = `W `MORE_P) (input a);
endmodule

module k_call #(
  parameter P = `MAX(`W, 2) // the larger one
  `MORE_P
) (input a);
endmodule

module k_branch #(
  parameter P =
`ifdef C
    1
`else
    2
`endif
  `MORE_P
) (input a);
endmodule

module k_body (input a);
  parameter P = 1 `MORE_P;
endmodule

module k_port (
  input a = 1'b0
  `MORE_I
);
endmodule

module k_fill (input [3:0] a = '0 `MORE_I);
endmodule

// The macro is a part of the value: it brings nothing.
module k_value #(
  parameter P = 1 + `W,
  parameter D = 4 `TWICE,
  parameter F = P ? `W : `MAX(1, 2)
) (
  input a
);
endmodule
