module top (
    clk,
    a,
    b,
    sel
);
input            clk;
input  [7:0]     a;
input  [7:0]     b;
input            sel;

wire             keep;

assign mix  = a & b;
assign same = (a == b);
assign wide = {a, b};

always @(posedge clk) begin
    q_reg <= a;
end

endmodule
