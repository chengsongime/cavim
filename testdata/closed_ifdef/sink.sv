module SINK (
    input wire clk
);
`ifndef FAST
    wire slow = clk;
`endif
endmodule
