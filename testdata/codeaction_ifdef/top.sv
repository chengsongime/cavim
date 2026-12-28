module top (
  input logic clk,
  input logic rst_n
);
  logic [7:0] a, b;
  sub u_sub (
    .clk  (clk),
    .rst_n(rst_n),
`ifdef HAS_DBG
    .dbg  (),
`endif
    .din  (a),
    .dout (b)
  );
endmodule
