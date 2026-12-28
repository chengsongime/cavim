module TOP (input logic clk, output logic [3:0] y);
  logic cfg;
  link link ();
  fifo fifo (.d (clk), .q (cfg));
  LINK_RX u_rx (.link (link), .clk (cfg), .y (y));
  LINK_TX u_tx (.link (link), .clk (cfg));
  initial $display("%b", fifo.q);
endmodule
