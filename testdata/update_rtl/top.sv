module TOP (input wire clk, input types::req_t req);
  LANE #(.DATA_W(8)) U_LANE (.clk(clk), .req(req));
  NETS U_NETS (.clk(clk));
endmodule

module LANE #(parameter DATA_W = 8) (input wire clk, input types::req_t req);
  localparam HALF = DATA_W / 2;
  UNIT #(.W(DATA_W)) U_A (
    .clk (clk),
    .go  (req.go & ~req.flush),
    .din (req.d)
  );
  UNIT #(.W(HALF)) U_B (
    .clk (clk),
    .go  (req.go),
    // .flush (req.flush),
    .din (req.d[3:0])
  );
endmodule

module NETS (input wire clk);
  wire w_full;
  wire [2:0] tag;
  UNIT U_ONE (.clk(clk), .go(clk), .flush(clk), .din(4'h1), .dout(), .tag(tag), .full(full_n));
  UNIT U_TWO (.clk(clk), .go(clk), .flush(clk), .din(4'h1), .dout(), .tag(tag_n), .full(w_full));
endmodule
