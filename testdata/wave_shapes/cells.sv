module DFF #(parameter W = 1) (
    input  logic         clk,
    input  logic         rst_n,
    input  logic [W-1:0] d,
    output logic [W-1:0] q
);
always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) q <= '0;
    else        q <= d;
endmodule

// The state register of a protected state machine: a cell around a cell.
module STATE_REG #(parameter type T = logic) (
    input  logic clk,
    input  logic rst_n,
    input  T     state_i,
    output T     state_o
);
logic [$bits(T)-1:0] raw;
DFF #(.W($bits(T))) U_DFF (.clk(clk), .rst_n(rst_n), .d(state_i), .q(raw));
assign state_o = T'(raw);
endmodule
