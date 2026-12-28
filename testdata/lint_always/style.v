module style #(
    parameter W = 8
) (
    input clk,
    input en,
    input [1:0] sel,
    input [W-1:0] d,
    output reg [W-1:0] q,
    output reg [W-1:0] held,
    output reg [W-1:0] y,
    output reg [W-1:0] z
);

always @(posedge clk) begin
    q = d;
end

always @(*) begin
    if (en)
        held = d;
end

always @(sel or d) begin
    y <= d;
end

// Nothing to report: a default with a parameter, every value of a case.
always @(*) begin
    z[W-1:0] = {W{1'b0}};
    case (sel)
        2'b00: z = d;
        2'b01, 2'b10: z = ~d;
        2'b11: z = {W{1'b1}};
    endcase
    if (en)
        z[sel] = 1'b1;
end
endmodule
