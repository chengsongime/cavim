module ports(
    clk
   ,rst
   ,gnt
);
input clk, rst;
output gnt;
assign gnt = clk & rst;
endmodule
