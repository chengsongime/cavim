module late (
    input  logic clk,
    output logic q
);
  sub u_sub (.clk(clk), .q(q));
endmodule
