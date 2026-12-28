module STREAM (
    input  logic clk,
    input  logic first,
    input  logic last_burst_i,
    input  logic rst_n,
    output logic q
);
assign q = clk;
endmodule

module BOARD (
    input  logic       clk_in,
    input  logic       reset_in,
    output logic [7:0] cnt
);
always_ff @(posedge clk_in) begin
    if (reset_in) begin
        cnt <= '0;
    end
    else begin
        cnt <= cnt + 1'b1;
    end
end
endmodule

module GATE (
    input  logic clk_i,
    input  logic rst_ni,
    input  logic clk_en_i,
    input  logic clk_sel_i,
    input  logic rst_en_i,
    output logic q_o
);
assign q_o = clk_i;
endmodule

module BOTH (
    input  logic clk,
    input  logic rst,
    input  logic rst_n,
    output logic q
);
assign q = clk;
endmodule
