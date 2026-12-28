// Used twice in top: one text for both ends of a lane 0 to lane 1 route.
module lane (
  input  logic clk,
  output logic q
);
  prod u_prod (.clk (clk));
  cons u_cons (.clk (clk), .q (q));
endmodule
