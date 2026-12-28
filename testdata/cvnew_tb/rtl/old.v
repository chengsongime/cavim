module OLD #(parameter W = 4) (
    input          clk_i,
    input          rst_ni,
    input  [W-1:0] a,
    output [W-1:0] y
);
assign y = a;
endmodule
