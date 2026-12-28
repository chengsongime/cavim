module DUAL (
    input  logic clkwr,
    input  logic clkrd,
    input  logic rstwr,
    input  logic rstrd,
    output logic q
);
assign q = clkwr & clkrd & rstwr & rstrd;
endmodule

module RSTB (
    input  logic       clk,
    input  logic       rstb,
    output logic [7:0] cnt
);
always_ff @(posedge clk) begin
    if (!rstb) begin
        cnt <= '0;
    end
    else begin
        cnt <= cnt + 1'b1;
    end
end
endmodule

// A reset synchronizer: the name of the testbench's reset is an output.
module RSYNC (
    input  logic clk,
    input  logic rst,
    output logic rst_n
);
assign rst_n = ~rst;
endmodule

module OSC (
    input  logic en_i,
    output logic clk,
    output logic rst_n
);
assign clk   = en_i;
assign rst_n = en_i;
endmodule

module DOMS (
    input  logic clk_a,
    input  logic rst_a_n,
    input  logic clk_b,
    input  logic rst_b_n,
    input  logic rst_n,
    output logic q
);
assign q = clk_a & clk_b & rst_a_n & rst_b_n & rst_n;
endmodule

module HIGHS (
    input  logic clk_a,
    input  logic rst_a,
    input  logic clk_b,
    input  logic rst_n,
    input  logic clk_c,
    input  logic rst_c,
    output logic q
);
assign q = clk_a & clk_b & clk_c & rst_a & rst_n & rst_c;
endmodule

module NOTES #(
    /* the modes, see http://a.b */ parameter types_pkg::two_e MODE = types_pkg::T_B,
    parameter /* http://a.b */ types_pkg::two_e NEXT = types_pkg::T_A,
    parameter int WIDTH = types_pkg::WIDTH // of the /* bus
) (
    input  logic             clk,
    output logic [WIDTH-1:0] q
);
assign q = WIDTH'(MODE) & WIDTH'(NEXT);
endmodule
