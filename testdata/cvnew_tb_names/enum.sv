module LABELS #(
    parameter mode_pkg::mul_e   MUL    = mode_pkg::MUL_FAST, // parameter int MUL = 1,
    parameter mode_pkg::bit_e   BITS   = mode_pkg::BIT_FULL,
                                BITS_B = mode_pkg::BIT_NONE,
    parameter mode_pkg::round_e ROUND  = MUL == mode_pkg::MUL_FAST ? mode_pkg::ROUND_UP : mode_pkg::ROUND_DOWN,
    parameter mode_pkg::addr_t  START  = 32'h2000,
    parameter int               WIDTH  = mode_pkg::WIDTH,
                                DEPTH  = WIDTH * 2,
    parameter                   PLAIN  = mode_pkg::WIDTH
) (
    input  logic             clk_i,
    input  logic             rst_ni,
    input  logic [WIDTH-1:0] a_i,
    output logic [DEPTH-1:0] y_o
);
assign y_o = MUL == mode_pkg::MUL_FAST && BITS == BITS_B && ROUND == mode_pkg::ROUND_UP ? START[DEPTH-1:0] : {PLAIN{a_i[0]}};
endmodule

module IMPORTED import mode_pkg::*; #(
    parameter mul_e        MUL  = MUL_FAST,
    parameter bit_e        BITS = bit_e'(1),
    parameter int unsigned W    = 4
) (
    input  logic         clk_i,
    input  logic         rst_ni,
    input  logic [W-1:0] a_i,
    output logic         y_o
);
assign y_o = MUL == MUL_FAST && BITS == BIT_FULL && ^a_i;
endmodule
