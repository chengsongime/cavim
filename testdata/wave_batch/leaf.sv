module LEAF(input wire wr_valid, input wire [7:0] wr_data, output wire wr_ready);
    wire wrong = wr_data[7];
    wire wr_hidden = wrong && wr_valid;
    wire fire = wr_valid && (wr_data[3:1] != 3'b000) && wr_valid; // wrong
    wire indexed = wr_data[wrong];
    assign wr_ready = wr_valid & wr_data[0];
    initial $display("wrong wr_hidden");
endmodule
