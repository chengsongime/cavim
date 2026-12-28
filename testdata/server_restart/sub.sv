module sub (
    input  logic clk,
    output logic q
);
  leaf u_leaf (.clk(clk), .q(q));
endmodule
