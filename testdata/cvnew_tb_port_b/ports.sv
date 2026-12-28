// Every reset here is active high.
module SDPRAM (
    input  logic       clka,
    input  logic       wea,
    input  logic [3:0] addra,
    input  logic [7:0] dina,
    input  logic       clkb,
    input  logic       rstb,
    input  logic       enb,
    input  logic [3:0] addrb,
    output logic [7:0] doutb,
    output logic [7:0] runs
);
logic [7:0] mem [16];
always_ff @(posedge clka) begin
    if (wea) begin
        mem[addra] <= dina;
    end
end
always_ff @(posedge clkb) begin
    if (rstb) begin
        doutb <= '0;
        runs  <= '0;
    end
    else begin
        runs <= runs + 1'b1;
        if (enb) begin
            doutb <= mem[addrb];
        end
    end
end
endmodule

module L2C (
    input  logic       clk,
    input  logic       rst_l2,
    output logic [7:0] runs
);
always_ff @(posedge clk) begin
    if (rst_l2) begin
        runs <= '0;
    end
    else begin
        runs <= runs + 1'b1;
    end
end
endmodule

module ABIN (
    input  logic       clk_a_in,
    input  logic       clk_b_in,
    input  logic       rst_a_in,
    input  logic       rst_b_in,
    output logic       qa,
    output logic [7:0] runs
);
always_ff @(posedge clk_a_in) begin
    qa <= rst_a_in;
end
always_ff @(posedge clk_b_in) begin
    if (rst_b_in) begin
        runs <= '0;
    end
    else begin
        runs <= runs + 1'b1;
    end
end
endmodule

module PLL (
    input  logic clk,
    input  logic rst_n,
    input  logic clkstable,
    input  logic clkok,
    output logic q
);
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        q <= 1'b0;
    end
    else begin
        q <= clkstable & clkok;
    end
end
endmodule
