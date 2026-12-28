module part (
  input  logic a_i,
  input  logic b_i,
  input  logic c_i,
  input  logic d_i
);
endmodule

module lists (input logic x);
  part i_1 (.a_i(), .b_i(), .c_i(x), .d_i(x));
  part i_2 (.a_i(x), .c_i(x), .b_i(), .d_i());
  part i_3 (.b_i(), .d_i());
  part i_4 (
    .a_i ( x ), .b_i (),
    .c_i ( x ), // c
    .d_i (   )
  );
  part i_5 (
    .a_i ( x )
    , .b_i (   )
    , .c_i ( x )
  );
  part i_6 (
    .b_i (   ),
    .d_i (   ) );
  part i_7 (
    .b_i (
    ),
    .c_i ( x ), .b_x ()
  );
endmodule
