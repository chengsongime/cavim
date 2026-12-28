module LEAF(input wire clk, input wire [7:0] data);
    wire flag = clk & data[0];
    wire hidden = ~clk;
endmodule
