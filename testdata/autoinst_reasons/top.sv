`define UNUSED_PIN(x) . x ()

module top (
  input  logic       clk,
  input  logic [3:0] d,
  output logic [3:0] q
);
  kid u_macro (
    .clk (clk),
    .d   (d),
    `UNUSED_PIN (busy)
  );
  kid u_position (clk, d, , );
  kid u_star (.q (q), .*);
  kid u_array [1:0] (.clk (clk));
  nowhere u_unknown (.clk (clk));
endmodule
