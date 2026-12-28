module inst (
  input logic clk,
  input logic rst_n
);
  logic [7:0] a, b;
  ports u_ports (
    .clk  (clk),
    .rst_n(rst_n),
`ifdef HAS_DBG
    .dbg  (),
`endif
    .din  (a),
    .dout (b)
  );
  ports u_tail (
    .clk  (clk),
    .rst_n(rst_n),
    .din  (a),
    .dout ());
  assign a = b;
endmodule
