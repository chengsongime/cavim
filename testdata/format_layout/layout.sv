`define VX_LATENCY 4
`define CHECK(x) \
  wire checked_``x;
module layout #(
    parameter NUM_WAYS  = 1,  // associativity
    parameter LINE_SIZE = 16  // bytes in a line
) (
    input  wire        clk,   // clock
    input  wire [31:0] raw,   // data
    input  wire [3:0]  code,
    output reg  [31:0] out    // result
);
    localparam IDLE  = 2'd0,
               READ  = 2'd1,
               WRITE = 2'd2;
    `CHECK(clk)
    wire [31:0] raw_part_number_one_of_two = raw;
    wire [31:0] raw_part_number_two_of_two = raw;
    wire [31:0] sum_of_the_parts = raw_part_number_one_of_two + raw_part_number_two_of_two + `VX_LATENCY;
    wire [4:0] five = raw[4:0]; wire [5:0] six = raw[5:0]; // spyglass disable W528 a waiver of two declarations here
    wire [31:0] packed_value = {8'hff, widen_five_bits(raw[15:11]), widen_six_bits(raw[10:5]), widen_five_bits(raw[4:0])};
    function [7:0] widen_five_bits(input [4:0] v); widen_five_bits = {v, v[4:2]}; endfunction
    function [7:0] widen_six_bits(input [5:0] v); widen_six_bits = {v, v[5:4]}; endfunction
    always @(*) begin
        case (code)
            4'b0000, 4'b0001, 4'b0010, 4'b0011, 4'b0100, 4'b0101, 4'b0110, 4'b0111:
                out = packed_value ^ sum_of_the_parts;
            default: out = raw;
        endcase
    end
endmodule
