module chip (input logic clk);
  counter u_counter (.clk(clk));
endmodule

module counter (input logic clk);
  logic count_q;
  always_ff @(posedge clk) count_q <= !count_q;
endmodule

module monitor (input logic clk);
  logic seen_q;
  always_ff @(posedge clk) seen_q <= clk;
endmodule

module ring (input logic clk);
  logic ring_q;
  always_ff @(posedge clk) ring_q <= !ring_q;
endmodule
