// The lowRISC way to write: two blanks, `logic`, blanks inside ( net ).
module tick_gen (
  input  logic       clk_i,
  output logic [3:0] tick_cnt_o,
  output logic       tick_on_o
);
  assign tick_cnt_o = {4{clk_i}};
  assign tick_on_o = clk_i;
endmodule

module tick_use (
  input logic       clk_i,
  input logic [3:0] use_cnt_i,
  input logic       use_on_i
);
endmodule

module left_unit (
  input  logic clk_i,
  output logic busy_o
);
  assign busy_o = clk_i;
  tick_gen i_gen (
    .clk_i,
    .tick_cnt_o (  ), // the count
    .tick_on_o  ()
  );
endmodule

// No implicit nets here: an input needs its `wire`.
`default_nettype none
module right_unit (
  input  wire logic clk_i,
  input  logic rst_ni, // last
  output logic idle_o
);
  assign idle_o = rst_ni;
  tick_use i_use (
    .clk_i      ( clk_i ) // no comma behind it
  );
endmodule
`default_nettype wire

module old_unit (
  input wire  clk_i,
  output reg  seen_o
);
  tick_gen i_gen (.clk_i(clk_i), .tick_cnt_o(), .tick_on_o());
endmodule

module soc (
  input logic clk_i
);
  logic busy, idle, rst_n;
  assign rst_n = busy;

  left_unit i_left (
    .clk_i,
    .busy_o ( busy )
  );

  right_unit i_right (
    .clk_i  ( clk_i ),
    .rst_ni ( rst_n ),
    .idle_o ( idle  ) /* idle */
  );

  old_unit i_old (.clk_i(clk_i), .seen_o());
endmodule
