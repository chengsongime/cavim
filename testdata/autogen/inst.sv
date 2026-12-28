module inst_top (input logic clk, input logic [7:0] d, output logic [7:0] q);
  kid u_kid (
    // clocks
    .clk (clk), // main; 50 MHz
    /* data */ .d (d), // from top
    .q (q)
  );
endmodule
